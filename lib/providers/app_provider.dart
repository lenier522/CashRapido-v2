import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../services/cloud_sync_service.dart';

import 'package:local_auth/local_auth.dart';

import 'dart:convert';

import '../services/receipt_cloud_service.dart';
import '../services/widget_service.dart';

import 'package:crypto/crypto.dart';

import '../models/models.dart';
import '../models/currency_conversion.dart';
import '../models/exchange_rate_history_entry.dart';
import '../services/currency_conversion_service.dart';

import 'dart:async';

import '../models/payment_method.dart';
import '../services/budget_alert_state.dart';
import '../services/localization_service.dart';
import '../services/notification_service.dart';
import '../services/export_service.dart';
import '../services/drive_service.dart';
import '../services/ad_service.dart';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../services/backup_service.dart';
import '../licences/apklis.dart';
import '../licences/art_pay.dart';
import '../licences/license_expiry.dart';
import '../licences/license_type.dart';
import '../services/trial_service.dart';
import '../services/app_icon_service.dart';

import 'package:cashrapido/utils/number_format_utils.dart';

import '../models/recurring_transaction.dart';
import '../models/notification_item.dart';
import '../models/saving_goal.dart';
import '../models/net_worth_snapshot.dart';
import '../services/changelog_service.dart';
import '../services/app_info.dart';

/// Representación fuera de línea del perfil de Google de la sesión anterior.
///
/// Permite que la app muestre el nombre, email y foto del usuario de inmediato
/// sin bloquear el arranque y sin mostrar «Invitado» cuando no hay conexión.
class CachedGoogleAccount implements GoogleSignInAccount {
  @override
  final String? displayName;
  @override
  final String email;
  @override
  final String id;
  @override
  final String? photoUrl;
  @override
  final String? serverAuthCode;

  CachedGoogleAccount({
    this.displayName,
    required this.email,
    this.id = '',
    this.photoUrl,
    this.serverAuthCode,
  });

  @override
  Future<GoogleSignInAuthentication> get authentication =>
      throw UnsupportedError('Offline profile is cached');

  @override
  Future<Map<String, String>> get authHeaders =>
      throw UnsupportedError('Offline profile is cached');

  @override
  Future<void> clearAuthCache() async {}
}

class AppProvider with ChangeNotifier {
  /// Centinela para que `editTransaction` distinga "no cambiar recibo" de
  /// "quitar recibo" al recibir `null`.
  static const Object _keepReceipt = Object();

  late Box<InternalTransaction> _transactionBox;
  late Box<Category> _categoryBox;
  late Box<AccountCard> _cardBox;
  late Box<RecurringTransaction> _recurringBox;
  late Box<NotificationItem> _notificationBox;
  late Box<SavingGoal> _savingGoalBox;
  late Box<NetWorthSnapshot> _netWorthBox;

  List<InternalTransaction> _transactions = [];
  List<Category> _categories = [];
  List<AccountCard> _cards = [];
  List<RecurringTransaction> _recurringTransactions = [];
  List<NotificationItem> _notifications = [];
  List<SavingGoal> _savingGoals = [];
  List<NetWorthSnapshot> _netWorthSnapshots = [];

  /// Recurrentes visibles. Los de cuentas bloqueadas se conservan en Hive,
  /// pero no se muestran hasta activar una licencia.
  List<RecurringTransaction> get recurringTransactions {
    final Set<String> blockedIds = _blockedCardIds;
    if (blockedIds.isEmpty) return _recurringTransactions;
    return _recurringTransactions
        .where(
          (RecurringTransaction recurring) =>
              !blockedIds.contains(recurring.accountId),
        )
        .toList(growable: false);
  }

  List<NotificationItem> get notifications =>
      _notifications..sort((a, b) => b.date.compareTo(a.date));
  int get unreadNotificationsCount =>
      _notifications.where((n) => !n.isRead).length;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  static String decimalSeparator = '.';

  String get currentDecimalSeparator => decimalSeparator;

  Future<void> setDecimalSeparator(String separator) async {
    decimalSeparator = separator;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('decimal_separator', separator);
    notifyListeners();
  }

  String _chartType = 'Pie'; // Default
  String get chartType => _chartType;

  // Biometrics
  bool _biometricsEnabled = false;
  bool get biometricsEnabled => _biometricsEnabled;
  final LocalAuthentication auth = LocalAuthentication();

  // Daily Streak
  int _streakDays = 0;
  int get streakDays => _streakDays;
  DateTime? _lastLoginDate;

  int _availableRandomPlans = 0;
  int get availableRandomPlans => _availableRandomPlans;

  List<String> _loginDates = [];
  List<String> get loginDates => _loginDates;

  // Ad Service
  final AdService _adService = AdService();
  AdService get adService => _adService;

  int _adsWatched = 0;
  int get adsWatched => _adsWatched;

  LicenseType _targetLicenseForAds = LicenseType.monthlyPersonal; // Default

  /// Obtiene la cantidad de anuncios necesarios para desbloquear una licencia
  /// - Semanales: 3, 5, 7 anuncios (Personal, Pro, Enterprise)
  /// - Mensuales: 10, 25, 35 anuncios (Personal, Pro, Enterprise)
  /// - Anuales: 50, 100, 150 anuncios (Personal, Pro, Enterprise)
  int get adsTarget {
    final level = _targetLicenseForAds.level;
    final period = _targetLicenseForAds.period;

    // Base de anuncios por nivel
    int baseAds;
    switch (level) {
      case LicenseLevel.personal:
        baseAds = 10;
        break;
      case LicenseLevel.pro:
        baseAds = 25;
        break;
      case LicenseLevel.enterprise:
        baseAds = 35;
        break;
      case LicenseLevel.free:
        return 0;
    }

    // Multiplicador por período
    switch (period) {
      case LicensePeriod.weekly:
        return (baseAds * 0.3).ceil(); // 30% de anuncios
      case LicensePeriod.monthly:
        return baseAds; // 100% de anuncios
      case LicensePeriod.annual:
        return baseAds * 5; // 500% de anuncios (más económico a largo plazo)
      case LicensePeriod.lifetime:
        return 0;
    }
  }

  void setAdTargetLicense(LicenseType type) {
    _targetLicenseForAds = type;
    notifyListeners();
  }

  // AI Chat
  bool _aiChatEnabled = false;
  bool get aiChatEnabled => _aiChatEnabled;

  // PIN & Password
  String? _appPinHash;
  String? _appPasswordHash;
  bool get hasPinSet => _appPinHash != null && _appPinHash!.isNotEmpty;
  bool get hasPasswordSet =>
      _appPasswordHash != null && _appPasswordHash!.isNotEmpty;

  // Licenses & Restrictions
  // Licenses & Restrictions
  LicenseType _licenseType = LicenseType.free;
  LicenseType get licenseType {
    if (!kIsWeb && Platform.isWindows) {
      return LicenseType.monthlyEnterprise; // Fully unlocked on Windows after MAC/Code Activation
    }
    return _licenseType;
  }

  /// Fecha y hora exactas en que vence el plan actual.
  ///
  /// El nombre conserva el histórico, pero ya no es la fecha de activación:
  /// guarda el vencimiento exacto (con hora) para coincidir con Apklis.
  DateTime? _licenseActivationDate;
  DateTime? get licenseActivationDate => _licenseActivationDate;

  // --- Prueba gratuita de 7 días ---
  //
  // La ventana y el bloqueo viven en [TrialService]; aquí solo se expone el
  // estado para la UI y para el gating de capacidades.
  DateTime? _trialStart;
  bool _trialExempt = false;

  /// Momento en que empezó la prueba gratuita.
  DateTime? get trialStartDate => _trialStart;

  /// Momento en que termina la prueba gratuita.
  DateTime? get trialEndsAt {
    final DateTime? start = _trialStart;
    return start == null ? null : TrialService.endsAt(start);
  }

  /// Instalaciones anteriores a la prueba: se mantienen sin bloqueo.
  bool get isTrialExempt => _trialExempt;

  /// `true` mientras la prueba de 7 días siga vigente.
  bool get isTrialActive {
    if (_trialExempt) return false;
    final DateTime? start = _trialStart;
    return start != null && TrialService.isWithinWindow(start);
  }

  /// `true` si toca avisar de la prueba de 7 días.
  ///
  /// Con una licencia de pago vigente el aviso sobra: el usuario ya tiene plan
  /// y sus cuentas no se bloquean al terminar la prueba.
  bool get showsTrialBanner => isTrialActive && licenseType == LicenseType.free;

  /// Tiempo restante de prueba (cero si ya terminó).
  Duration get trialRemaining {
    final DateTime? start = _trialStart;
    if (start == null) return Duration.zero;
    return _trialExempt ? Duration.zero : TrialService.remaining(start);
  }

  /// `true` cuando la ventana de prueba ya pasó (haya o no plan).
  bool get isTrialExpired => !_trialExempt && !isTrialActive;

  /// `true` cuando la prueba terminó sin un plan de pago vigente.
  ///
  /// En ese estado los datos no se borran, pero las cuentas adicionales quedan
  /// bloqueadas hasta que el usuario active una licencia.
  bool get isTrialExpiredWithoutPlan =>
      isTrialExpired && licenseType == LicenseType.free;

  /// Las instalaciones exentas y los usuarios con plan vigente pueden usar
  /// todas sus cuentas sin bloqueo.
  bool get _allAccountsUnlocked =>
      isPromoActive ||
      _trialExempt ||
      isTrialActive ||
      licenseType.level != LicenseLevel.free;

  /// `true` si la cuenta está bloqueada por el fin de la prueba.
  ///
  /// La primera cuenta (la principal) siempre queda disponible; las demás
  /// necesitan una licencia activa. El bloqueo manual de la tarjeta se maneja
  /// aparte con [AccountCard.isLocked].
  bool isAccountBlockedByTrial(AccountCard card) {
    if (_allAccountsUnlocked) return false;
    if (_cards.isEmpty) return false;
    return card.id != _cards.first.id;
  }

  /// `true` si la cuenta no puede usarse por bloqueo manual o de licencia.
  bool isAccountUsable(AccountCard card) =>
      !card.isLocked && !isAccountBlockedByTrial(card);

  /// `true` si el identificador corresponde a una cuenta bloqueada por prueba.
  bool isCardIdBlockedByTrial(String cardId) {
    final int index = _cards.indexWhere(
      (AccountCard card) => card.id == cardId,
    );
    if (index == -1) return false;
    return isAccountBlockedByTrial(_cards[index]);
  }

  /// Indica si hay una licencia **Empresarial vigente** (no vencida).
  ///
  /// Requiere nivel `enterprise` y que la fecha de vencimiento
  /// ([licenseActivationDate], que Art-Pay/Apklis siempre establece) no haya
  /// pasado. Se usa, entre otras cosas, para autorizar el cambio de icono.
  bool get isEnterpriseActive {
    if (licenseType.level != LicenseLevel.enterprise) return false;
    final DateTime? expires = licenseActivationDate;
    if (expires == null) return true;
    return !DateTime.now().isAfter(expires);
  }

  /// Sincroniza el icono de la app con la licencia actual y la elección
  /// guardada del usuario (vuelve al icono por defecto al vencer el plan).
  Future<void> _syncAppIcon() async {
    final String? selected = await AppIconService.selectedKey();
    if (!kIsWeb && Platform.isWindows) {
      return; // Sin alias nativo en escritorio.
    }
    await AppIconService.applyForLicense(
      isEnterpriseActive: isEnterpriseActive,
      selectedKey: selected,
    );
  }

  void setLicenseType(LicenseType type, {DateTime? expirationDate}) {
    _licenseType = type;
    if (type != LicenseType.free) {
      // Se guarda la fecha y hora exacta del vencimiento para que coincida con
      // Apklis, que cuenta desde el instante de la compra. Art-Pay aporta su
      // propia fecha; Apklis, PayPal, anuncios y las pruebas se calculan
      // sumando la duración del plan desde ahora.
      _licenseActivationDate =
          expirationDate ??
          DateTime.now().add(Duration(days: type.durationDays));
    } else {
      _licenseActivationDate = null;
    }

    SharedPreferences.getInstance().then((prefs) {
      prefs.setInt('license_type', type.index);
      if (type != LicenseType.free) {
        // Plan adquirido: las cuentas adicionales vuelven a estar disponibles.
        // Se conserva la marca histórica de conversión, pero el bloqueo real
        // depende de que el plan siga vigente.
        prefs.setBool(TrialService.convertedKey, true);
        prefs.remove(TrialService.lockedNoticeKey);
      }
      if (_licenseActivationDate != null) {
        // Formato definitivo: fecha exacta de vencimiento.
        prefs.setString(
          'license_expiration_date',
          _licenseActivationDate!.toIso8601String(),
        );
        prefs.remove('license_activation_date');
      } else {
        prefs.remove('license_activation_date');
        prefs.remove('license_expiration_date');
      }
    });
    _invalidateCaches();
    // El nivel/caducidad de la licencia dicta qué icono debe verse: si el
    // plan venció, aquí se vuelve al icono por defecto.
    unawaited(_syncAppIcon());
    notifyListeners();
  }

  /// Lee el vencimiento de la licencia y migra el formato antiguo.
  ///
  /// `license_expiration_date` es la fuente principal. El valor legado
  /// `license_activation_date` se interpreta con [LicenseExpiry.resolve]: las
  /// versiones con el error guardaban ahí el vencimiento, no la activación, y
  /// sumarle otra vez la duración alargaba el plan al doble. Tras resolverlo,
  /// se reescribe en el formato nuevo para no volver a interpretarlo.
  Future<void> _loadLicenseExpiry(SharedPreferences prefs) async {
    final String? exact = prefs.getString('license_expiration_date');
    final String? activation = prefs.getString('license_activation_date');

    _licenseActivationDate = LicenseExpiry.resolve(
      durationDays: _licenseType.durationDays,
      expirationRaw: exact,
      activationRaw: activation,
    );

    if (exact == null && activation != null && _licenseActivationDate != null) {
      await prefs.setString(
        'license_expiration_date',
        _licenseActivationDate!.toIso8601String(),
      );
      await prefs.remove('license_activation_date');
    }
  }

  /// Vuelve a leer licencia y prueba desde disco.
  ///
  /// Se usa al reanudar la app para que un plan vencido o una prueba terminada
  /// bloqueen las cuentas adicionales sin necesidad de reiniciar.
  Future<void> refreshAccessState() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    final int licenseIndex =
        prefs.getInt('license_type') ?? LicenseType.free.index;
    if (licenseIndex >= 0 && licenseIndex < LicenseType.values.length) {
      _licenseType = LicenseType.values[licenseIndex];
    }

    await _loadLicenseExpiry(prefs);
    _checkLicenseExpiration();

    final String? trialStartRaw = prefs.getString(TrialService.startKey);
    _trialStart = trialStartRaw == null
        ? DateTime.now()
        : DateTime.tryParse(trialStartRaw) ?? DateTime.now();
    _trialExempt = prefs.getBool(TrialService.exemptKey) ?? false;

    _invalidateCaches();
    notifyListeners();
  }

  void _checkLicenseExpiration() {
    // Windows logic uses MAC address and Activation Codes, ignoring traditional Android/iOS Licenses.
    if (!kIsWeb && Platform.isWindows) {
      return;
    }

    if (_licenseType == LicenseType.free) return;

    if (_licenseActivationDate != null) {
      // _licenseActivationDate now holds the exact expiration date because we parse it in _init()
      if (DateTime.now().isAfter(_licenseActivationDate!)) {
        // Expired
        setLicenseType(LicenseType.free);
      }
    }
  }

  // Payment System
  // Change this variable to build for different regions
  final bool _isCuba = true;
  bool get isCuba => _isCuba;

  List<PaymentMethod> get paymentMethods {
    if (_isCuba) {
      final cubaMethods = [
        PaymentMethod(
          id: 'apklis',
          name: 'Apklis',
          iconAsset: 'assets/icons/apklis.png', // Placeholder
          isEnabled: true,
          isVisible: true,
        ),
        PaymentMethod(
          id: 'transfermovil',
          name: 'Transfermóvil',
          iconAsset: 'assets/icons/transfermovil.png',
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'enzona',
          name: 'EnZona',
          iconAsset: 'assets/icons/enzona.png',
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'test_cuba',
          name: 'Prueba (Test)',
          iconAsset: 'assets/icons/test.png',
          isEnabled: false,
          isVisible: false,
          isTest: true,
        ),
        PaymentMethod(
          id: 'art_pay',
          name: 'Art-Pay (.lic)',
          iconAsset: 'assets/icons/art_pay.png', // Fallback to Icons.payment if not found
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'qvapay',
          name: 'QvaPay',
          iconAsset: 'assets/icons/qvapay.png',
          isEnabled: false,
          isVisible: false,
        ),
      ];
      if (kIsWeb || Platform.isWindows) {
        cubaMethods.removeWhere(
          (m) => m.id == 'apklis' || m.id == 'transfermovil',
        );
      }
      return cubaMethods;
    } else {
      return [
        PaymentMethod(
          id: 'watch_ads',
          name: 'Ver Anuncios (Gratis)',
          iconAsset: 'assets/icons/video_ads.png',
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'stripe',
          name: 'Stripe',
          iconAsset: 'assets/icons/stripe.png',
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'paypal',
          name: 'PayPal',
          iconAsset: 'assets/icons/paypal.png',
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'qvapay',
          name: 'QvaPay',
          iconAsset: 'assets/icons/qvapay.png',
          isEnabled: true,
          isVisible: true,
        ),
        PaymentMethod(
          id: 'google_play',
          name: 'Google Play',
          iconAsset: 'assets/icons/google_play.png',
          isEnabled: false,
          isVisible: false,
        ),
        PaymentMethod(
          id: 'test_intl',
          name: 'Prueba (Test)',
          iconAsset: 'assets/icons/test.png',
          isEnabled: false,
          isVisible: false,
          isTest: true,
        ),
        PaymentMethod(
          id: 'art_pay',
          name: 'Art-Pay (.lic)',
          iconAsset: 'assets/icons/art_pay.png', // Fallback to Icons.payment if not found
          isEnabled: false,
          isVisible: false,
        ),
      ];
    }
  }

  Future<String?> simulatePayment(
    String methodId,
    LicenseType targetLicense,
  ) async {
    if (methodId == 'test_cuba' || methodId == 'test_intl') {
      // Simulate network delay only for test methods
      await Future.delayed(const Duration(seconds: 2));
      setLicenseType(targetLicense);
      return null; // Success
    }

    if (methodId == 'apklis') {
      final status = await ApklisService.purchase(targetLicense);

      // Check for strict success ONLY
      if (status.paid) {
        setLicenseType(targetLicense);
        return null; // Success
      }

      // Return the specific error from Apklis
      return ApklisService.humanizeError(status.error);
    }

    // PayPal: delegado a la UI (licenses_screen abre el checkout)
    if (methodId == 'paypal') {
      return '__paypal__'; // Sentinel → la pantalla abre PayPalCheckoutView
    }

    // Default error for unknown methods
    return 'Método no implementado';
  }

  // Ad Logic
  Future<void> watchAdForLicense() async {
    // This just prepares tracking, verification happens after ad view callback
    // Actually, we need a callback from UI.
    // But we can expose a method to increment.
  }

  Future<void> incrementAdsWatched() async {
    _adsWatched++;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('ads_watched', _adsWatched);

    if (_adsWatched >= adsTarget) {
      // Unlock Selected License with proper duration
      setLicenseType(
        _targetLicenseForAds,
        expirationDate: DateTime.now().add(
          Duration(days: _targetLicenseForAds.durationDays),
        ),
      );
      // Reset counter
      _adsWatched = 0;
      await prefs.setInt('ads_watched', 0);
    }
    notifyListeners();
  }

  /// Verifies if user has an active Apklis or Art-Pay license and restores it
  /// This is used when user reinstalls the app to recover their purchased license
  Future<String?> verifyAndRestoreLicense() async {
    try {
      // 1. Try Art-Pay
      final artPayResult = await ArtPayService.verifyAndRestoreLicense();
      if (artPayResult != null &&
          artPayResult.success &&
          artPayResult.productToken != null) {
        final licenseType = ArtPayService.getLicenseTypeFromToken(
          artPayResult.productToken!,
        );
        if (licenseType != null) {
          setLicenseType(
            licenseType,
            expirationDate: artPayResult.accessExpiresAt,
          );
          return null; // Success with Art-Pay
        }
      }

      // 2. Try Apklis
      final status = await ApklisService.verify();

      if (!status.paid) {
        // User doesn't have an active license
        String errorMsg = ApklisService.humanizeError(status.error);
        if (artPayResult != null &&
            !artPayResult.success &&
            artPayResult.errorMessage != null) {
          return 'Art-Pay: ${artPayResult.errorMessage}\\nApklis: $errorMsg';
        }
        return errorMsg;
      }

      final licenseType = ApklisService.getLicenseTypeFromUUID(status.license);

      if (licenseType == null) {
        return 'Licencia no reconocida. Contacta con soporte.';
      }

      // Apklis solo confirma si la compra está pagada; no devuelve la fecha de
      // vencimiento. Si ya hay un plan vigente guardado se conserva su
      // vencimiento exacto para que verificar la compra no reinicie el conteo
      // ni alargue el plan. En un dispositivo nuevo no hay fecha y se usa la
      // duración del plan desde ahora.
      final DateTime? current = licenseActivationDate;
      final DateTime? keep = current != null && current.isAfter(DateTime.now())
          ? current
          : null;
      setLicenseType(licenseType, expirationDate: keep);
      return null; // Success
    } catch (e) {
      String errorMsg = e.toString().replaceFirst('Exception: ', '');
      return 'Error al verificar: $errorMsg';
    }
  }

  // Capability Getters

  /// Durante la prueba gratuita de 7 días todo está desbloqueado **excepto**
  /// IA, copias en Google Drive y copias de seguridad locales, que siguen
  /// requiriendo un plan de pago.
  bool get _trialUnlocked => isTrialActive;

  bool get isPremium {
    // For backward compatibility or general "Not Free" check
    return _trialUnlocked || _licenseType != LicenseType.free;
  }

  // Specific Capabilities

  int get maxCards {
    if (isPromoActive || _trialUnlocked) return 999;
    final level = _licenseType.level;
    switch (level) {
      case LicenseLevel.free:
        return 1;
      case LicenseLevel.personal:
        return 3; // 2 + 1 free
      case LicenseLevel.pro:
        return 4; // Requested: 4 cards for Pro
      case LicenseLevel.enterprise:
        return 999;
    }
  }

  bool get canAddCard {
    if (maxCards == 999) return true;
    return _cards.length < maxCards;
  }

  // Legacy holiday promo (dead code — date passed).
  bool get isHolidayPromo =>
      DateTime.now().isBefore(DateTime(2026, 1, 11)); // Promo ended

  bool get isPromoActive => isHolidayPromo;

  // Features unlocked at PERSONAL level or higher
  bool get canTransfer =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level != LicenseLevel.free;
  bool get canSecurizeCard =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level != LicenseLevel.free; // Lock/Limit
  bool get canViewDetailedStats =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level != LicenseLevel.free; // Day/Week/Year/Range
  bool get canChangePassword =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level != LicenseLevel.free;
  bool get canAddCurrency =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level != LicenseLevel.free;
  bool get canImportData =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level != LicenseLevel.free;

  // Features locked at Pro level or higher
  bool get canExportData =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;

  /// Copias de seguridad locales: siguen siendo de pago incluso durante la
  /// prueba gratuita. Las desbloquea cualquier plan de pago vigente.
  bool get canBackupLocal => licenseType.isPaid;

  // Fuera de la prueba: IA y Google Drive siguen siendo de pago.
  bool get canSyncDrive =>
      isPromoActive || _licenseType.level == LicenseLevel.enterprise;
  bool get canUseAI =>
      isPromoActive || _licenseType.level == LicenseLevel.enterprise;

  bool get canUseBiometrics =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;

  // Enterprise Only
  bool get canUseScanner =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;
  bool get canUseMoreActions =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;
  bool get canExportPDF =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;

  // Features locked at Pro level or higher
  bool get canChangeCardPIN =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canChangeAppPIN =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canCreateCategory =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canFilterStatsAccount =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canFilterStatsByIndividualAccount =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;
  bool get canReorderCards =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canManageBanks =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canExportExcel =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.pro.index;
  bool get canCustomizeCharts =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;

  // New Feature: TransferMovil Integration (Personal or higher)
  bool _transferMovilEnabled = false;
  bool get transferMovilEnabled => _transferMovilEnabled;

  bool get canUseTransferMovil =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level.index >= LicenseLevel.personal.index;

  /// Acceso real a Transfermóvil desde los atajos.
  ///
  /// `transferMovilEnabled` es una preferencia persistida: sobrevive al
  /// vencimiento de la licencia, así que por sí sola no autoriza nada. La
  /// licencia vigente (o promo/prueba) sigue siendo obligatoria.
  bool get canAccessTransferMovil =>
      canUseTransferMovil && transferMovilEnabled;

  // Widgets (Enterprise Only)
  bool get canUseWidgets =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;

  bool get canUseBusinessModule =>
      isPromoActive ||
      _trialUnlocked ||
      _licenseType.level == LicenseLevel.enterprise;

  Future<void> setTransferMovilEnabled(bool enabled) async {
    if (enabled && !canUseTransferMovil) {
      throw Exception("Esta función requiere licencia Personal o superior");
    }
    _transferMovilEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('transfermovil_enabled', enabled);
    notifyListeners();
  }

  // Notifications
  bool _notificationsEnabled = false;
  bool get notificationsEnabled => _notificationsEnabled;

  bool _dailyReminderEnabled = true;
  bool get dailyReminderEnabled => _dailyReminderEnabled;

  int _dailyReminderHour = 9;
  int get dailyReminderHour => _dailyReminderHour;

  int _dailyReminderMinute = 0;
  int get dailyReminderMinute => _dailyReminderMinute;

  bool _tipsEnabled = true;
  bool get tipsEnabled => _tipsEnabled;

  bool _budgetAlertsEnabled = true;
  bool get budgetAlertsEnabled => _budgetAlertsEnabled;

  /// Clave de preferencias donde se guarda qué alertas de presupuesto ya se
  /// mostraron. El valor es un JSON `{categoryId: "yyyy-M:80|100"}` que se
  /// reinicia de forma natural al cambiar de mes.
  static const String _budgetAlertStateKey = 'budget_alert_state';

  final NotificationService _notificationService = NotificationService();

  // Export
  final ExportService _exportService = ExportService();

  // Localization
  Locale? _currentLocale;
  Locale? get currentLocale => _currentLocale;

  // Currency
  String _mainCurrency = 'CUP';
  String get mainCurrency => _mainCurrency;

  /// Tasas directas contra la moneda principal.
  ///
  /// Se mantiene como caché para las exportaciones y para [BusinessProvider],
  /// que trabajan con el formato histórico `moneda -> principal`.
  Map<String, double> _exchangeRates = {};
  Map<String, double> get exchangeRates => _exchangeRates;

  /// Tasas configuradas por el usuario, una fila por par de monedas.
  List<CurrencyConversion> _currencyConversions = <CurrencyConversion>[];
  List<CurrencyConversion> get currencyConversions =>
      List<CurrencyConversion>.unmodifiable(_currencyConversions);

  /// Cambios guardados de las tasas, de más reciente a más antiguo.
  List<ExchangeRateHistoryEntry> _exchangeRateHistory =
      <ExchangeRateHistoryEntry>[];
  List<ExchangeRateHistoryEntry> get exchangeRateHistory =>
      List<ExchangeRateHistoryEntry>.unmodifiable(_exchangeRateHistory);

  double getExchangeRate(String currencyCode) =>
      _exchangeRates[currencyCode.trim().toUpperCase()] ?? 1.0;

  /// Tasa entre dos monedas cualquiera, incluyendo la inversa y los cruces.
  double? getConversionRate(String fromCode, String toCode) =>
      CurrencyConversionService.findRate(
        _currencyConversions,
        fromCode,
        toCode,
      );

  /// Convierte [amount] de una moneda a otra usando las tasas configuradas.
  double convertCurrency(double amount, String fromCode, String toCode) =>
      CurrencyConversionService.convert(
        _currencyConversions,
        amount,
        fromCode,
        toCode,
      );

  /// Mantiene la firma histórica: [currencyCode] -> moneda principal.
  Future<void> setExchangeRate(String currencyCode, double rate) =>
      setCurrencyConversion(currencyCode, _mainCurrency, rate);

  /// Agrega o actualiza una tasa entre dos monedas.
  ///
  /// Solo se guarda una fila por par: si se introduce la dirección inversa,
  /// la fila existente se reemplaza por la nueva dirección y tasa. La
  /// conversión en el sentido contrario se calcula automáticamente.
  Future<void> setCurrencyConversion(
    String fromCode,
    String toCode,
    double rate,
  ) async {
    final String from = fromCode.trim().toUpperCase();
    final String to = toCode.trim().toUpperCase();
    if (from.isEmpty ||
        to.isEmpty ||
        from == to ||
        !rate.isFinite ||
        rate <= 0) {
      return;
    }

    final CurrencyConversion conversion = CurrencyConversion(
      fromCode: from,
      toCode: to,
      rate: rate,
    );
    final List<CurrencyConversion> previous = List<CurrencyConversion>.of(
      _currencyConversions,
    );
    final int index = _currencyConversions.indexWhere(
      (CurrencyConversion item) => item.samePair(conversion),
    );
    if (index == -1) {
      _currencyConversions.add(conversion);
    } else {
      _currencyConversions[index] = conversion;
    }

    _rebuildExchangeRates();
    notifyListeners();
    await _persistExchangeRates();
    await _recordExchangeRateChanges(previous, _currencyConversions);
  }

  /// Elimina una tasa; deja de existir también su conversión inversa.
  Future<void> removeCurrencyConversion(CurrencyConversion conversion) async {
    _currencyConversions.removeWhere(
      (CurrencyConversion item) => item.samePair(conversion),
    );
    _rebuildExchangeRates();
    notifyListeners();
    await _persistExchangeRates();
  }

  /// Reemplaza todas las tasas de una vez.
  ///
  /// Se usa desde el diálogo de configuración para que los cambios solo se
  /// apliquen al pulsar Guardar y no al cancelar.
  Future<void> replaceCurrencyConversions(
    List<CurrencyConversion> conversions,
  ) async {
    final List<CurrencyConversion> previous = List<CurrencyConversion>.of(
      _currencyConversions,
    );
    final List<CurrencyConversion> next = <CurrencyConversion>[];
    for (final CurrencyConversion conversion in conversions) {
      if (!conversion.isValid) continue;
      final int index = next.indexWhere(
        (CurrencyConversion item) => item.samePair(conversion),
      );
      if (index == -1) {
        next.add(conversion);
      } else {
        next[index] = conversion;
      }
    }

    _currencyConversions = next;
    _rebuildExchangeRates();
    notifyListeners();
    await _persistExchangeRates();
    await _recordExchangeRateChanges(previous, _currencyConversions);
  }

  /// Recalcula las tasas contra la moneda principal a partir de los pares.
  ///
  /// Esto conserva el formato antiguo para exportaciones y para el módulo de
  /// negocios, pero ahora incluye también conversiones cruzadas.
  void _rebuildExchangeRates() {
    final Set<String> codes = <String>{
      ...availableCurrencies.map((c) => c.code),
      ..._currencyConversions.expand(
        (CurrencyConversion c) => <String>[c.fromCode, c.toCode],
      ),
    };

    final Map<String, double> next = <String, double>{};
    for (final String rawCode in codes) {
      final String code = rawCode.trim().toUpperCase();
      if (code.isEmpty || code == _mainCurrency) continue;
      final double? rate = getConversionRate(code, _mainCurrency);
      if (rate != null && rate.isFinite && rate > 0) {
        next[code] = rate;
      }
    }
    _exchangeRates = next;
  }

  /// Persiste el formato nuevo y, a la vez, el mapa histórico.
  Future<void> _persistExchangeRates() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'exchange_rate_pairs',
      _currencyConversions
          .map((CurrencyConversion c) => jsonEncode(c.toJson()))
          .toList(),
    );
    await prefs.setString('exchange_rates', jsonEncode(_exchangeRates));
  }

  static const String _exchangeRateHistoryPrefsKey = 'exchange_rate_history';
  static const int _exchangeRateHistoryLimit = 300;

  /// Registra en el historial las tasas nuevas o modificadas.
  ///
  /// [previous] y [next] son las listas antes y después de guardar. Si un par
  /// conserva la misma dirección y el mismo valor no se registra nada, de modo
  /// que abrir y guardar el diálogo sin cambios no llena el historial.
  Future<void> _recordExchangeRateChanges(
    List<CurrencyConversion> previous,
    List<CurrencyConversion> next,
  ) async {
    final DateTime now = DateTime.now();
    final List<ExchangeRateHistoryEntry> changes = <ExchangeRateHistoryEntry>[];

    for (final CurrencyConversion conversion in next) {
      final int index = previous.indexWhere(
        (CurrencyConversion item) => item.samePair(conversion),
      );
      if (index != -1 && _sameRate(previous[index], conversion)) continue;
      changes.add(
        ExchangeRateHistoryEntry(
          fromCode: conversion.fromCode,
          toCode: conversion.toCode,
          rate: conversion.rate,
          savedAt: now,
        ),
      );
    }

    if (changes.isEmpty) return;

    _exchangeRateHistory.insertAll(0, changes);
    if (_exchangeRateHistory.length > _exchangeRateHistoryLimit) {
      _exchangeRateHistory.removeRange(
        _exchangeRateHistoryLimit,
        _exchangeRateHistory.length,
      );
    }
    notifyListeners();
    await _persistExchangeRateHistory();
  }

  static bool _sameRate(CurrencyConversion first, CurrencyConversion second) =>
      first.fromCode == second.fromCode &&
      first.toCode == second.toCode &&
      first.rate == second.rate;

  Future<void> _persistExchangeRateHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _exchangeRateHistoryPrefsKey,
      _exchangeRateHistory
          .map((ExchangeRateHistoryEntry entry) => jsonEncode(entry.toJson()))
          .toList(),
    );
  }

  /// Borra el historial de tasas sin tocar las tasas configuradas.
  Future<void> clearExchangeRateHistory() async {
    if (_exchangeRateHistory.isEmpty) return;
    _exchangeRateHistory.clear();
    notifyListeners();
    await _persistExchangeRateHistory();
  }

  /// Carga el formato nuevo o migra el mapa antiguo `moneda -> principal`.
  void _loadCurrencyConversions(SharedPreferences prefs) {
    final List<String>? pairsJson = prefs.getStringList('exchange_rate_pairs');
    if (pairsJson != null) {
      _currencyConversions = pairsJson
          .map((String raw) {
            try {
              final dynamic decoded = jsonDecode(raw);
              if (decoded is Map<String, dynamic>) {
                return CurrencyConversion.fromJson(decoded);
              }
            } catch (_) {
              // Se ignora una fila corrupta y se conservan las demás.
            }
            return null;
          })
          .whereType<CurrencyConversion>()
          .where((CurrencyConversion c) => c.isValid)
          .toList();
      return;
    }

    Map<String, double> legacy = <String, double>{};
    final String? ratesJson = prefs.getString('exchange_rates');
    if (ratesJson != null) {
      try {
        final dynamic decoded = jsonDecode(ratesJson);
        if (decoded is Map<String, dynamic>) {
          legacy = decoded.map(
            (key, value) => MapEntry(
              key,
              value is num ? value.toDouble() : double.tryParse('$value') ?? 0,
            ),
          );
        }
      } catch (_) {
        legacy = <String, double>{};
      }
    } else {
      final double? oldRate = prefs.getDouble('exchange_rate');
      if (oldRate != null) {
        legacy = <String, double>{'USD': oldRate};
      } else {
        legacy = <String, double>{'USD': 320.0, 'EUR': 340.0, 'MLC': 270.0};
      }
    }

    _currencyConversions = CurrencyConversionService.fromLegacyRates(
      legacy,
      _mainCurrency,
    );
  }

  void _loadExchangeRateHistory(SharedPreferences prefs) {
    final List<String>? stored = prefs.getStringList(
      _exchangeRateHistoryPrefsKey,
    );
    if (stored == null) return;

    _exchangeRateHistory = stored
        .map((String raw) {
          try {
            final dynamic decoded = jsonDecode(raw);
            if (decoded is Map<String, dynamic>) {
              return ExchangeRateHistoryEntry.fromJson(decoded);
            }
          } catch (_) {
            // Se ignora una entrada corrupta y se conservan las demás.
          }
          return null;
        })
        .whereType<ExchangeRateHistoryEntry>()
        .where((ExchangeRateHistoryEntry entry) => entry.isValid)
        .take(_exchangeRateHistoryLimit)
        .toList();
  }

  List<Currency> _customCurrencies = [];
  List<Currency> get customCurrencies => _customCurrencies;

  List<Currency> get availableCurrencies {
    final defaults = [
      Currency(code: 'CUP', symbol: '₱', name: 'Peso Cubano'),
      Currency(code: 'USD', symbol: '\$', name: 'US Dollar'),
      Currency(code: 'EUR', symbol: '€', name: 'Euro'),
      Currency(code: 'MLC', symbol: '\$', name: 'MLC'),
    ];
    return [...defaults, ..._customCurrencies];
  }

  /// Movimientos visibles para el usuario.
  ///
  /// Las transacciones de cuentas bloqueadas por fin de prueba se conservan en
  /// Hive y en las copias de seguridad, pero no se muestran ni cuentan hasta
  /// que se active una licencia.
  List<InternalTransaction> get transactions {
    final Set<String> blockedIds = _blockedCardIds;
    if (blockedIds.isEmpty) return _transactions;
    return _transactions
        .where(
          (InternalTransaction tx) =>
              tx.cardId == null || !blockedIds.contains(tx.cardId),
        )
        .toList(growable: false);
  }

  List<Category> get categories => _categories;

  /// Categorías visibles para un flujo concreto según su clasificación.
  ///
  /// [isExpense] `true` filtra a `expense + both`; `false` a `income + both`.
  /// Las categorías antiguas (sin `type`) se comportan como `both`.
  List<Category> categoriesFor(bool isExpense) => _categories
      .where((c) => CategoryTypes.allows(c.type, isExpense: isExpense))
      .toList();

  /// Todas las cuentas almacenadas, incluidas las bloqueadas.
  ///
  /// Se usa en pantallas que deben informar de las cuentas bloqueadas. La
  /// mayoría de la app debe seguir usando [cards].
  List<AccountCard> get allCards => List<AccountCard>.unmodifiable(_cards);

  /// Cuentas disponibles para operar.
  ///
  /// Si la prueba gratuita terminó sin licencia, solo se devuelve la principal.
  List<AccountCard> get cards => _cards
      .where((AccountCard card) => !isAccountBlockedByTrial(card))
      .toList(growable: false);

  /// Cuentas conservadas pero bloqueadas hasta activar una licencia.
  List<AccountCard> get lockedCards => _cards
      .where((AccountCard card) => isAccountBlockedByTrial(card))
      .toList(growable: false);

  bool get hasLockedAccounts => lockedCards.isNotEmpty;

  int get lockedAccountsCount => lockedCards.length;

  Set<String> get _blockedCardIds => _cards
      .where((AccountCard card) => isAccountBlockedByTrial(card))
      .map((AccountCard card) => card.id)
      .toSet();

  final Uuid _uuid = const Uuid();

  Future<void> init() async {
    try {
      _transactionBox = await Hive.openBox<InternalTransaction>('transactions');
      _categoryBox = await Hive.openBox<Category>('categories');
      _cardBox = await Hive.openBox<AccountCard>('cards');
      _recurringBox = await Hive.openBox<RecurringTransaction>(
        'recurring_transactions',
      );
      _notificationBox = await Hive.openBox<NotificationItem>('notifications');
      _savingGoalBox = await Hive.openBox<SavingGoal>('saving_goals');
      _netWorthBox = await Hive.openBox<NetWorthSnapshot>(
        'net_worth_snapshots',
      );
      CloudSyncService.registerBoxes(<String, Box<dynamic>>{
        'transactions': _transactionBox,
        'categories': _categoryBox,
        'cards': _cardBox,
        'recurring_transactions': _recurringBox,
        'notifications': _notificationBox,
        'saving_goals': _savingGoalBox,
        'net_worth_snapshots': _netWorthBox,
      });

      // Ensure Default Categories exist
      await _seedDefaultCategories();

      // Clean up legacy unconfigured default card if user has no transactions
      if (_transactionBox.isEmpty && _cardBox.length == 1) {
        final onlyCard = _cardBox.values.first;
        if (onlyCard.name == 'Efectivo' &&
            onlyCard.cardNumber == '0000' &&
            onlyCard.balance == 0.0) {
          await _cardBox.clear();
        }
      }

      final prefs = await SharedPreferences.getInstance();
      _aiChatEnabled = prefs.getBool('ai_chat_enabled') ?? false;

      _chartType = prefs.getString('chart_type') ?? 'Pie';
      _biometricsEnabled = prefs.getBool('biometrics_enabled') ?? false;
      _appPinHash = prefs.getString('app_pin_hash');
      _appPasswordHash = prefs.getString('app_password_hash');
      _notificationsEnabled = prefs.getBool('notifications_enabled') ?? true;
      _dailyReminderEnabled = prefs.getBool('daily_reminder_enabled') ?? true;
      _dailyReminderHour = prefs.getInt('daily_reminder_hour') ?? 9;
      _dailyReminderMinute = prefs.getInt('daily_reminder_minute') ?? 0;
      _tipsEnabled = prefs.getBool('tips_enabled') ?? true;
      _budgetAlertsEnabled = prefs.getBool('budget_alerts_enabled') ?? true;
      _transferMovilEnabled = prefs.getBool('transfermovil_enabled') ?? false;

      // Cargar perfil de Google en caché para disponibilidad inmediata y offline
      _cachedGoogleDisplayName = prefs.getString('google_user_display_name');
      _cachedGoogleEmail = prefs.getString('google_user_email');
      _cachedGooglePhotoUrl = prefs.getString('google_user_photo_url');
      _cachedGooglePhotoPath = prefs.getString('google_user_photo_path');
      _cachedGoogleIsConnected =
          prefs.getBool('google_user_is_connected') ?? false;

      // Carga la foto cacheada en memoria. Así se muestra de inmediato al
      // abrir la app y no depende de tener conexión.
      if (!kIsWeb && _cachedGooglePhotoPath != null) {
        if (!_cachedGoogleIsConnected || _cachedGoogleEmail == null) {
          _cachedGooglePhotoPath = null;
          _cachedGooglePhotoBytes = null;
          await prefs.remove('google_user_photo_path');
        } else {
          try {
            final file = File(_cachedGooglePhotoPath!);
            if (await file.exists()) {
              final bytes = await file.readAsBytes();
              if (bytes.isNotEmpty) {
                _cachedGooglePhotoBytes = bytes;
              } else {
                _cachedGooglePhotoPath = null;
                await prefs.remove('google_user_photo_path');
              }
            } else {
              _cachedGooglePhotoPath = null;
              await prefs.remove('google_user_photo_path');
            }
          } catch (_) {
            // Si la caché está dañada se ignora; la URL remota es el respaldo.
          }
        }
      }

      // Handle daily streak
      _streakDays = prefs.getInt('streak_days') ?? 0;
      _availableRandomPlans = prefs.getInt('available_random_plans') ?? 0;
      _loginDates = prefs.getStringList('login_dates') ?? [];

      final lastLoginStr = prefs.getString('last_login_date');
      if (lastLoginStr != null) {
        _lastLoginDate = DateTime.tryParse(lastLoginStr);
      }
      _calculateStreak(prefs);

      final sep = prefs.getString('decimal_separator') ?? '.';
      decimalSeparator = sep;

      final themeString = prefs.getString('theme_mode');
      if (themeString != null) {
        _themeMode = ThemeMode.values.firstWhere(
          (e) => e.toString() == themeString,
          orElse: () => ThemeMode.dark,
        );
      }

      // Programación del tema oscuro: horario guardado y temporizador activo.
      _darkModeScheduleEnabled =
          prefs.getBool('dark_mode_schedule_enabled') ?? false;
      _darkModeStartMinutes = prefs.getInt('dark_mode_start_minutes') ?? 1140;
      _darkModeEndMinutes = prefs.getInt('dark_mode_end_minutes') ?? 420;
      _startDarkModeScheduler();

      // Load Locale
      final String? langCode = prefs.getString('app_language');
      if (langCode != null) {
        _currentLocale = Locale(langCode);
      } // else ... existing fallback logic

      // Load Currency
      final String storedMainCurrency =
          prefs.getString('main_currency') ?? 'CUP';
      _mainCurrency = storedMainCurrency.trim().toUpperCase();
      if (_mainCurrency.isEmpty) _mainCurrency = 'CUP';
      final bool hadConversionPrefs = prefs.containsKey('exchange_rate_pairs');
      _loadCurrencyConversions(prefs);
      _loadExchangeRateHistory(prefs);

      final customCurrenciesJson = prefs.getStringList('custom_currencies');
      if (customCurrenciesJson != null) {
        _customCurrencies = customCurrenciesJson
            .map((e) => Currency.fromJson(jsonDecode(e)))
            .toList();
      }

      // La caché de tasas contra la moneda principal se calcula después de
      // cargar las monedas personalizadas.
      _rebuildExchangeRates();
      if (!hadConversionPrefs || prefs.getString('exchange_rates') == null) {
        // Migración del formato antiguo al nuevo; deja ambos formatos listos.
        await _persistExchangeRates();
      }

      // Load License
      final licenseIndex =
          prefs.getInt('license_type') ?? LicenseType.free.index;
      if (licenseIndex >= 0 && licenseIndex < LicenseType.values.length) {
        _licenseType = LicenseType.values[licenseIndex];
      }

      // Lee el vencimiento y migra el formato anterior si hace falta.
      await _loadLicenseExpiry(prefs);

      // Check Expiration
      _checkLicenseExpiration();

      // Estado de la prueba gratuita.
      final String? trialStartRaw = prefs.getString(TrialService.startKey);
      _trialStart = trialStartRaw == null
          ? DateTime.now()
          : DateTime.tryParse(trialStartRaw) ?? DateTime.now();
      _trialExempt = prefs.getBool(TrialService.exemptKey) ?? false;

      // Aplica el icono de la app según la licencia vigente y la elección
      // guardada (el estacional y el restablecimiento por vencimiento viven
      // en AppIconService.applyForLicense).
      unawaited(_syncAppIcon());

      // Fallback locale logic if not set above
      if (_currentLocale == null) {
        final systemLoc = ui.window.locale;
        if (['es', 'en', 'fr'].contains(systemLoc.languageCode)) {
          _currentLocale = Locale(systemLoc.languageCode);
        } else {
          _currentLocale = const Locale('es');
        }
      }

      // Load Custom Banks
      _customBanks = prefs.getStringList('custom_banks') ?? [];

      _fetchData();
      _processRecurringTransactions();
      _isInitialized = true;
    } catch (e, stacktrace) {
      print(
        'Critical error during AppProvider initialization: $e\n$stacktrace',
      );
      try {
        _fetchData();
      } catch (_) {}
      // No se marca isInitialized: evita fotos/acciones sobre datos parciales.
    } finally {
      _isLoading = false;
      notifyListeners();

      // Inicialización no bloqueante en segundo plano para arranque instantáneo
      unawaited(_initBackgroundServices());
    }
  }

  /// Inicializa servicios externos pesados (anuncios, notificaciones, widgets y Google Drive)
  /// de forma asíncrona sin retrasar la visualización inicial de la pantalla.
  Future<void> _initBackgroundServices() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    final prefs = await SharedPreferences.getInstance();

    // 1. Notificaciones
    try {
      await _notificationService.initialize();
      if (_notificationsEnabled) {
        await _notificationService.scheduleAllNotifications(
          _currentLocale?.languageCode ?? 'es',
          dailyReminderEnabled: _dailyReminderEnabled,
          dailyReminderHour: _dailyReminderHour,
          dailyReminderMinute: _dailyReminderMinute,
          tipsEnabled: _tipsEnabled,
        );
      }
    } catch (e) {
      if (kDebugMode) print('Notification init error: $e');
    }

    // 2. Anuncios
    try {
      _adsWatched = prefs.getInt('ads_watched') ?? 0;
      _adService.onAdLoadedListener = notifyListeners;
      await _adService.initialize();
      _adService.loadRewardedAd();
    } catch (e) {
      if (kDebugMode) print('AdService init error: $e');
    }

    // 3. Widgets de inicio
    try {
      await WidgetService.initialize();
      await _updateWidgetsIfNeeded();
    } catch (e) {
      if (kDebugMode) print('WidgetService init error: $e');
    }

    // 4. Reconexión silenciosa de Google Drive (no bloquea, timeout 4s)
    await _restoreDriveSession();

    // 5. Detectar versión nueva y crear notificación interna
    await _checkNewVersionNotification(prefs);
  }

  /// Compara la versión actual con la última vista.
  /// Si es diferente, crea una notificación en la bandeja interna de la app.
  Future<void> _checkNewVersionNotification(SharedPreferences prefs) async {
    try {
      const seenKey = 'last_seen_changelog_version';
      final lastSeen = prefs.getString(seenKey);
      final current = AppInfo.version;

      if (lastSeen == current) return; // misma versión, nada que hacer

      // Leer el changelog y obtener la entrada de la versión actual
      final entry = await ChangelogService.entryFor(current);
      if (entry == null) return;

      final changesSummary = entry.changes
          .take(5)
          .map((c) => '• $c')
          .join('\n');

      await addNotificationItem(
        title: '🎉 CashRapido ${AppInfo.version} disponible',
        body: changesSummary.isNotEmpty
            ? changesSummary
            : 'Nueva versión instalada. Revisa las novedades.',
      );

      await prefs.setString(seenKey, current);
    } catch (e) {
      if (kDebugMode) print('Error checking new version: $e');
    }
  }

  /// Recarga las listas desde Hive tras recuperar la copia de la nube.
  void refreshFromBoxes() {
    _fetchData();
    notifyListeners();
  }

  void _fetchData() {
    _transactions = _transactionBox.values.toList().cast<InternalTransaction>();
    _categories = _categoryBox.values.toList().cast<Category>();
    // Clean up any duplicate cards that might have been introduced by previous bug
    final uniqueCards = <String>{};
    final keysToRemove = [];
    for (var key in _cardBox.keys) {
      final card = _cardBox.get(key);
      if (card != null) {
        if (uniqueCards.contains(card.id)) {
          keysToRemove.add(key);
        } else {
          uniqueCards.add(card.id);
        }
      }
    }
    if (keysToRemove.isNotEmpty) {
      _cardBox.deleteAll(keysToRemove);
    }

    _cards = _cardBox.values.toList().cast<AccountCard>();
    _recurringTransactions = _recurringBox.values
        .toList()
        .cast<RecurringTransaction>();
    _notifications = _notificationBox.values.toList().cast<NotificationItem>();
    _savingGoals = _savingGoalBox.values.toList().cast<SavingGoal>();
    _netWorthSnapshots = _netWorthBox.values.toList().cast<NetWorthSnapshot>();

    // Sort transactions by date desc
    _transactions.sort((a, b) => b.date.compareTo(a.date));
    _invalidateCaches();
  }

  void _processRecurringTransactions() {
    final now = DateTime.now();
    bool updated = false;

    for (var r in _recurringTransactions) {
      if (r.autoRegister && now.isAfter(r.nextExecutionDate)) {
        // No ejecutar movimientos automáticos sobre cuentas bloqueadas.
        if (isCardIdBlockedByTrial(r.accountId)) continue;

        // Find currency
        final card = _cards.firstWhere(
          (c) => c.id == r.accountId,
          orElse: () => AccountCard(
            id: '',
            name: '',
            balance: 0,
            currency: 'CUP',
            cardNumber: '',
            expiryDate: '',
            colorValue: 0,
          ),
        );

        // Create the transaction
        final newTrans = InternalTransaction(
          id: _uuid.v4(),
          amount: r.isIncome ? r.amount : -r.amount,
          currency: card.currency,
          categoryId: r.categoryId,
          date: now,
          title: r.title,
          cardId: r.accountId,
        );
        _transactions.insert(0, newTrans);
        _transactionBox.put(newTrans.id, newTrans);

        // Update card balance safely without creating duplicates
        final updatedCard = card.copyWith(
          balance: double.parse(
            (card.balance + (r.isIncome ? r.amount : -r.amount))
                .toStringAsFixed(2),
          ),
        );
        final listIndex = _cards.indexWhere((c) => c.id == card.id);
        if (listIndex != -1) {
          _cards[listIndex] = updatedCard;
        }
        final boxIndex = _cardBox.values.toList().indexWhere(
          (c) => c.id == card.id,
        );
        if (boxIndex != -1) {
          _cardBox.putAt(boxIndex, updatedCard);
        }

        // Update the next execution date
        DateTime nextDate = r.nextExecutionDate;
        switch (r.recurrence) {
          case 'diario':
            nextDate = nextDate.add(const Duration(days: 1));
            break;
          case 'semanal':
            nextDate = nextDate.add(const Duration(days: 7));
            break;
          case 'quincenal':
            nextDate = nextDate.add(const Duration(days: 15));
            break;
          case 'mensual':
            nextDate = DateTime(
              nextDate.year,
              nextDate.month + 1,
              nextDate.day,
              nextDate.hour,
              nextDate.minute,
            );
            break;
          case 'trimestral':
            nextDate = DateTime(
              nextDate.year,
              nextDate.month + 3,
              nextDate.day,
              nextDate.hour,
              nextDate.minute,
            );
            break;
          case 'anual':
            nextDate = DateTime(
              nextDate.year + 1,
              nextDate.month,
              nextDate.day,
              nextDate.hour,
              nextDate.minute,
            );
            break;
        }

        final updatedR = r.copyWith(nextExecutionDate: nextDate);
        final rIndex = _recurringTransactions.indexWhere((rt) => rt.id == r.id);
        if (rIndex != -1) {
          _recurringTransactions[rIndex] = updatedR;
          _recurringBox.put(r.id, updatedR);
        }

        // Add Notification
        final notif = NotificationItem(
          id: _uuid.v4(),
          title: r.isIncome
              ? 'Ingreso Recurrente: ${r.title}'
              : 'Gasto Recurrente: ${r.title}',
          body: r.isIncome
              ? 'Se ha registrado automáticamente un ingreso por \$${r.amount.toFormattedString(2)} en la cuenta ${card.name}.'
              : 'Se ha registrado automáticamente un gasto por \$${r.amount.toFormattedString(2)} en la cuenta ${card.name}.',
          date: now,
        );
        _notificationBox.put(notif.id, notif);
        _notifications.insert(0, notif);

        updated = true;
      }
    }

    if (updated) {
      _invalidateCaches();
    }
  }

  void _calculateStreak(SharedPreferences prefs) {
    final now = DateTime.now();
    final todayStr =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    if (!_loginDates.contains(todayStr)) {
      _loginDates.add(todayStr);
      prefs.setStringList('login_dates', _loginDates);
    }

    if (_lastLoginDate == null) {
      _streakDays = 1;
    } else {
      final today = DateTime(now.year, now.month, now.day);
      final lastLoginDay = DateTime(
        _lastLoginDate!.year,
        _lastLoginDate!.month,
        _lastLoginDate!.day,
      );
      final diffDays = today.difference(lastLoginDay).inDays;

      if (diffDays == 1) {
        _streakDays++;
        // Reward every 50 days
        if (_streakDays % 50 == 0) {
          _availableRandomPlans++;
          prefs.setInt('available_random_plans', _availableRandomPlans);
        }
      } else if (diffDays > 1) {
        _streakDays = 1;
      }
      // If diffDays == 0, already logged in today, keep streak the same.
    }
    _lastLoginDate = now;
    prefs.setInt('streak_days', _streakDays);
    prefs.setString('last_login_date', _lastLoginDate!.toIso8601String());

    WidgetService.updateStreakWidget(
      streakDays: _streakDays,
      loginDates: _loginDates,
    );
  }

  Future<void> claimRandomPlan() async {
    if (_availableRandomPlans > 0) {
      final types = LicenseType.values
          .where((t) => t != LicenseType.free)
          .toList();
      types.shuffle();
      final randomType = types.first;
      _availableRandomPlans--;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('available_random_plans', _availableRandomPlans);

      final durationDays = randomType.durationDays > 0
          ? randomType.durationDays
          : 30;
      setLicenseType(
        randomType,
        expirationDate: DateTime.now().add(Duration(days: durationDays)),
      );
    }
  }

  // --- Caching ---
  final Map<String, double> _spentCache = {};
  final Map<String, double> _incomeCache = {};

  void _invalidateCaches() {
    _spentCache.clear();
    _incomeCache.clear();
  }

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  // --- Transactions ---

  bool validateCardForTransaction(String cardId, {String? pin}) {
    final cardIndex = _cards.indexWhere((c) => c.id == cardId);
    if (cardIndex == -1) return false;

    final card = _cards[cardIndex];
    if (isAccountBlockedByTrial(card)) {
      throw Exception(
        "La cuenta está bloqueada hasta que actives una licencia.",
      );
    }
    if (card.isLocked) {
      throw Exception("La tarjeta está bloqueada.");
    }

    if (card.pin != null && card.pin!.isNotEmpty) {
      if (pin == null || pin != card.pin) {
        throw Exception("PIN incorrecto.");
      }
    }
    return true;
  }

  Future<String?> addTransaction({
    required double amount,
    required String title,
    required String categoryId,
    required String currency, // 'CUP', 'USD', 'EUR'
    String? cardId, // Optional link to card
    DateTime? date,
    bool bypassBalanceCheck =
        false, // Set true for business-linked transactions
    String? receiptImageFileName,
  }) async {
    // Las cuentas adicionales quedan bloqueadas al terminar la prueba. El
    // filtro de UI no es suficiente: la operación también se rechaza aquí.
    if (cardId != null && isCardIdBlockedByTrial(cardId)) {
      return "cuenta_bloqueada";
    }

    // Validate balance before adding expense (skip for business transactions)
    if (!bypassBalanceCheck && cardId != null && amount < 0) {
      final cardIndex = _cards.indexWhere((c) => c.id == cardId);
      if (cardIndex != -1) {
        final card = _cards[cardIndex];
        double newBalance = double.parse(
          (card.balance + amount).toStringAsFixed(2),
        );

        // Check if expense would cause negative balance (with tolerance for float representation)
        if (newBalance < -0.005) {
          return "saldo_insuficiente"; // Return error code
        }
      }
    }

    final transaction = InternalTransaction(
      id: _uuid.v4(),
      amount: amount,
      title: title,
      categoryId: categoryId,
      currency: currency,
      date: date ?? DateTime.now(),
      cardId: cardId, // Save the link
      receiptImageFileName: receiptImageFileName,
    );

    await _transactionBox.add(transaction);
    _transactions.insert(0, transaction);
    _invalidateCaches();

    // Update Card Balance if linked
    if (cardId != null) {
      final cardIndex = _cards.indexWhere((c) => c.id == cardId);
      if (cardIndex != -1) {
        final card = _cards[cardIndex];
        double newBalance = double.parse(
          (card.balance + amount).toStringAsFixed(2),
        );

        final updatedCard = card.copyWith(balance: newBalance);

        await editCard(updatedCard);
      }
    }

    notifyListeners();

    // Update balance widget if enabled
    _updateWidgetsIfNeeded();

    // Aviso persistente de presupuesto (solo gastos con categoría presupuestada)
    if (amount < 0) {
      await _maybeNotifyBudgetExceeded(categoryId);
    }

    return null; // Success
  }

  /// Update widgets with current main card balance and stats
  Future<void> _updateWidgetsIfNeeded() async {
    try {
      final List<AccountCard> availableCards = cards;
      if (availableCards.isEmpty) {
        // Sin cuentas disponibles el widget no debe seguir mostrando saldos.
        await WidgetService.updateAllWidgets(0, _mainCurrency);
        return;
      }

      // Find main card (first available card)
      final mainCard = availableCards.first;
      await WidgetService.updateAllWidgets(mainCard.balance, mainCard.currency);

      // Update stats widget with this month's transactions of available cards.
      final now = DateTime.now();
      final thisMonthTxs = _transactions
          .where((t) {
            return _isAccessibleTransaction(t) &&
                t.date.year == now.year &&
                t.date.month == now.month;
          })
          .map((t) => (amount: t.amount, date: t.date))
          .toList();

      await WidgetService.computeAndUpdateStatsWidget(
        transactions: thisMonthTxs,
        currency: mainCard.currency,
      );

      // Update streak widget
      await WidgetService.updateStreakWidget(
        streakDays: _streakDays,
        loginDates: _loginDates,
      );
    } catch (e) {
      debugPrint('Error updating widgets: $e');
    }
  }

  Future<void> deleteTransaction(String transactionId) async {
    final index = _transactions.indexWhere((t) => t.id == transactionId);
    if (index == -1) return;

    final transaction = _transactions[index];

    if (transaction.cardId != null &&
        isCardIdBlockedByTrial(transaction.cardId!)) {
      return;
    }

    // Revert Balance
    if (transaction.cardId != null) {
      final cardIndex = _cards.indexWhere((c) => c.id == transaction.cardId);
      if (cardIndex != -1) {
        final card = _cards[cardIndex];
        // If it was Income (+), we subtract. If Expense (-), we add (subtracting negative).
        double newBalance = double.parse(
          (card.balance - transaction.amount).toStringAsFixed(2),
        );
        final updatedCard = card.copyWith(balance: newBalance);
        await editCard(updatedCard);
      }
    }

    // Delete from Hive
    final key = _transactionBox.keys.firstWhere(
      (k) => _transactionBox.get(k)?.id == transactionId,
      orElse: () => null,
    );
    if (key != null) {
      await _transactionBox.delete(key);
    }

    _transactions.removeAt(index);
    _invalidateCaches();
    await ReceiptCloudService.deleteReceipt(transaction.receiptImageFileName);
    notifyListeners();
  }

  Future<void> editTransaction(
    String transactionId, {
    required double newAmount,
    required String newTitle,
    required String newCategoryId,
    required String newCurrency,
    Object? newReceiptImageFileName = _keepReceipt,
  }) async {
    final index = _transactions.indexWhere((t) => t.id == transactionId);
    if (index == -1) return;

    final oldTransaction = _transactions[index];

    if (oldTransaction.cardId != null &&
        isCardIdBlockedByTrial(oldTransaction.cardId!)) {
      throw Exception(
        "Esta cuenta está bloqueada hasta que actives una licencia.",
      );
    }

    // Update Card Balance if linked
    if (oldTransaction.cardId != null) {
      final cardIndex = _cards.indexWhere((c) => c.id == oldTransaction.cardId);
      if (cardIndex != -1) {
        final card = _cards[cardIndex];

        // Calculate what the balance would be without the old transaction
        double baseBalance = double.parse(
          (card.balance - oldTransaction.amount).toStringAsFixed(2),
        );

        // Calculate new balance with the new transaction
        double proposedBalance = double.parse(
          (baseBalance + newAmount).toStringAsFixed(2),
        );

        // If proposed balance would be negative, adjust the transaction amount
        double finalAmount = newAmount;
        double finalBalance = proposedBalance;

        if (proposedBalance < -0.005) {
          // Adjust so balance stays at 0
          // baseBalance + finalAmount = 0
          // finalAmount = -baseBalance
          finalAmount = -baseBalance;
          finalBalance = 0.0;
        }

        final updatedCard = card.copyWith(balance: finalBalance);

        // Update card in Hive and list
        final hiveIndex = _cardBox.values.toList().indexWhere(
          (c) => c.id == updatedCard.id,
        );
        if (hiveIndex != -1) {
          await _cardBox.putAt(hiveIndex, updatedCard);
          _cards[cardIndex] = updatedCard;
        }

        // Update the newAmount parameter for transaction save
        newAmount = finalAmount;
      }
    }

    // Update Transaction
    final String? receiptImageFileName =
        identical(newReceiptImageFileName, _keepReceipt)
        ? oldTransaction.receiptImageFileName
        : newReceiptImageFileName as String?;

    final updatedTx = InternalTransaction(
      id: oldTransaction.id,
      amount: newAmount,
      title: newTitle,
      categoryId: newCategoryId,
      currency: newCurrency,
      date: oldTransaction.date,
      cardId: oldTransaction.cardId,
      receiptImageFileName: receiptImageFileName,
    );

    // Save to Hive
    final key = _transactionBox.keys.firstWhere(
      (k) => _transactionBox.get(k)?.id == transactionId,
      orElse: () => null,
    );
    if (key != null) {
      await _transactionBox.put(key, updatedTx);
    }
    _transactions[index] = updatedTx;
    _invalidateCaches();
    if (oldTransaction.receiptImageFileName != receiptImageFileName) {
      await ReceiptCloudService.deleteReceipt(
        oldTransaction.receiptImageFileName,
      );
    }
    notifyListeners();

    // Reevalúa el presupuesto de la categoría afectada tras la edición.
    if (newAmount < 0) {
      await _maybeNotifyBudgetExceeded(newCategoryId);
    }
  }

  Future<void> transferBetweenCards({
    required String fromCardId,
    required String toCardId,
    required double amount,
    double exchangeRate = 1.0,
  }) async {
    final fromCardIndex = _cards.indexWhere((c) => c.id == fromCardId);
    final toCardIndex = _cards.indexWhere((c) => c.id == toCardId);

    if (fromCardIndex == -1 || toCardIndex == -1) return;

    final fromCard = _cards[fromCardIndex];
    final toCard = _cards[toCardIndex];
    if (isAccountBlockedByTrial(fromCard) || isAccountBlockedByTrial(toCard)) {
      throw Exception(
        "Una de las cuentas está bloqueada hasta que actives una licencia.",
      );
    }

    final destinationAmount = amount * exchangeRate;

    String getCardName(AccountCard c) =>
        c.isCash ? c.name : (c.bankName ?? 'Tarjeta');
    String getCardSuffix(AccountCard c) => c.isCash
        ? ''
        : (c.cardNumber.length >= 4
              ? c.cardNumber.substring(c.cardNumber.length - 4)
              : c.cardNumber);

    // 1. Deficit from Source
    await addTransaction(
      amount: -amount,
      title: "Transferencia a ${getCardName(toCard)} ${getCardSuffix(toCard)}",
      categoryId: "transfer_out", // Need a valid ID or handle this
      currency: fromCard.currency,
      cardId: fromCardId,
    );

    // 2. Add to Destination
    await addTransaction(
      amount: destinationAmount,
      title: "Recibido de ${getCardName(fromCard)} ${getCardSuffix(fromCard)}",
      categoryId: "transfer_in",
      currency: toCard.currency,
      cardId: toCardId,
    );
  }

  // --- Categories ---

  Future<void> addCategory({
    required String name,
    required int iconCode,
    required int colorValue,
    double? monthlyBudget,
    String type = CategoryTypes.both,
  }) async {
    final category = Category(
      id: _uuid.v4(),
      name: name,
      iconCode: iconCode,
      colorValue: colorValue,
      isCustom: true,
      monthlyBudget: monthlyBudget,
      type: CategoryTypes.normalize(type),
    );
    // Las categorías nuevas se muestran al principio de la lista.
    _categories.insert(0, category);
    await _persistCategoryBoxOrder();
    notifyListeners();
  }

  /// Reconstruye la caja de categorías en el orden actual de [_categories].
  ///
  /// Los objetos `Category` conservan su `id`, así que los movimientos que las
  /// referencian por `categoryId` siguen apuntando a la misma categoría; solo
  /// cambia el orden de presentación (nuevas primero).
  Future<void> _persistCategoryBoxOrder() async {
    await _categoryBox.clear();
    for (final Category cat in _categories) {
      await _categoryBox.add(cat);
    }
  }

  /// Actualiza una categoría existente conservando su id, su condición de
  /// personalizada y todos los movimientos que la referencian.
  Future<void> editCategory({
    required String categoryId,
    required String name,
    required int iconCode,
    required int colorValue,
    double? monthlyBudget,
    String type = CategoryTypes.both,
  }) async {
    final index = _categories.indexWhere((c) => c.id == categoryId);
    if (index == -1) return;
    final old = _categories[index];
    final updated = Category(
      id: old.id,
      name: name,
      iconCode: iconCode,
      colorValue: colorValue,
      isCustom: old.isCustom,
      monthlyBudget: monthlyBudget,
      type: CategoryTypes.normalize(type),
    );
    final key = _categoryBox.keys.firstWhere(
      (k) => _categoryBox.get(k)?.id == categoryId,
      orElse: () => null,
    );
    if (key != null) {
      await _categoryBox.put(key, updated);
    }
    _categories[index] = updated;
    notifyListeners();
  }

  Future<void> editCategoryBudget(String categoryId, double budget) async {
    final index = _categories.indexWhere((c) => c.id == categoryId);
    if (index != -1) {
      final old = _categories[index];
      final updated = Category(
        id: old.id,
        name: old.name,
        iconCode: old.iconCode,
        colorValue: old.colorValue,
        isCustom: old.isCustom,
        monthlyBudget: budget,
        type: old.type,
      );
      final key = _categoryBox.keys.firstWhere(
        (k) => _categoryBox.get(k)?.id == categoryId,
        orElse: () => null,
      );
      if (key != null) {
        await _categoryBox.put(key, updated);
      }
      _categories[index] = updated;
      notifyListeners();
    }
  }

  // --- Cards ---

  Future<void> reorderCards(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = _cards.removeAt(oldIndex);
    _cards.insert(newIndex, item);

    await _cardBox.clear();
    await _cardBox.addAll(_cards);

    notifyListeners();
  }

  Future<void> addCard(AccountCard card) async {
    await _cardBox.add(card);
    _cards.add(card);
    notifyListeners();
  }

  // --- Card Management ---

  Future<void> editCard(AccountCard updatedCard) async {
    final index = _cardBox.values.toList().indexWhere(
      (c) => c.id == updatedCard.id,
    );
    if (index != -1) {
      await _cardBox.putAt(index, updatedCard);

      final listIndex = _cards.indexWhere((c) => c.id == updatedCard.id);
      if (listIndex != -1) {
        _cards[listIndex] = updatedCard;
      }
      notifyListeners();

      // Update widgets if main card changed
      await _updateWidgetsIfNeeded();
    }
  }

  /// Evita que al eliminar la principal se desbloquee otra cuenta sin pagar.
  bool canDeleteCard(String cardId) {
    if (_allAccountsUnlocked || _cards.length <= 1) return true;
    if (_cards.isEmpty) return true;
    return cardId != _cards.first.id;
  }

  Future<void> deleteCard(String cardId) async {
    if (!canDeleteCard(cardId)) return;

    final index = _cardBox.values.toList().indexWhere((c) => c.id == cardId);
    if (index != -1) {
      await _cardBox.deleteAt(index);
      _cards.removeWhere((c) => c.id == cardId);
      notifyListeners();

      // Update widgets since card list changed
      await _updateWidgetsIfNeeded();
    }
  }

  Future<void> toggleCardLock(String cardId) async {
    final index = _cardBox.values.toList().indexWhere((c) => c.id == cardId);
    if (index != -1) {
      final card = _cardBox.getAt(index);
      if (card != null) {
        final updatedCard = card.copyWith(isLocked: !card.isLocked);
        await _cardBox.putAt(index, updatedCard);

        // Update local list
        final listIndex = _cards.indexWhere((c) => c.id == cardId);
        if (listIndex != -1) {
          _cards[listIndex] = updatedCard;
        }
        notifyListeners();
      }
    }
  }

  Future<void> setCardPin(String cardId, String pin) async {
    final index = _cardBox.values.toList().indexWhere((c) => c.id == cardId);
    if (index != -1) {
      final card = _cardBox.getAt(index);
      if (card != null) {
        final updatedCard = card.copyWith(pin: pin);
        await _cardBox.putAt(index, updatedCard);

        final listIndex = _cards.indexWhere((c) => c.id == cardId);
        if (listIndex != -1) {
          _cards[listIndex] = updatedCard;
        }
        notifyListeners();
      }
    }
  }

  Future<void> setCardLimit(String cardId, double limit) async {
    final index = _cardBox.values.toList().indexWhere((c) => c.id == cardId);
    if (index != -1) {
      final card = _cardBox.getAt(index);
      if (card != null) {
        final updatedCard = card.copyWith(spendingLimit: limit);
        await _cardBox.putAt(index, updatedCard);

        final listIndex = _cards.indexWhere((c) => c.id == cardId);
        if (listIndex != -1) {
          _cards[listIndex] = updatedCard;
        }
        notifyListeners();
      }
    }
  }

  // --- Helpers / Seed ---

  Future<void> _seedDefaultCategories() async {
    // 1. Clean up existing duplicates first
    await _cleanupDuplicateCategories();

    // 2. Retirar categorías por defecto que ya no forman parte del set
    //    inicial (solo las que ningún movimiento/recurrente referencia).
    await _removeRetiredDefaultCategories();

    final defaults = [
      Category(
        id: 'cat_food',
        name: 'Comida',
        iconCode: 0xe532,
        colorValue: 0xFFFFA726,
        type: CategoryTypes.expense,
      ), // restaurant
      Category(
        id: 'cat_home',
        name: 'Hogar',
        iconCode: 0xe318,
        colorValue: 0xFFAB47BC,
        type: CategoryTypes.expense,
      ), // home
      Category(
        id: 'cat_transfermovil',
        name: 'Transfermóvil',
        iconCode: 0xe5f0, // smartphone (Material Icons)
        colorValue: 0xFF2196F3, // Blue
        type: CategoryTypes.both,
      ),
      // Income Categories
      Category(
        id: 'cat_salary',
        name: 'Salario',
        iconCode: 0xe0b2, // attach_money or similar work icon
        colorValue: 0xFF4CAF50, // Green
        type: CategoryTypes.income,
      ),
      Category(
        id: 'cat_business',
        name: 'Negocio',
        iconCode: 0xe11c, // business_center or similar
        colorValue: 0xFF2196F3, // Blue
        type: CategoryTypes.income,
      ),
    ];

    for (var cat in defaults) {
      // Check by ID first, then by Name to prevent re-adding with new ID if we changed schema
      final bool existsById = _categoryBox.values.any((c) => c.id == cat.id);
      final bool existsByName = _categoryBox.values.any(
        (c) => c.name == cat.name,
      );

      if (!existsById && !existsByName) {
        await _categoryBox.add(cat);
        _categories.add(cat);
      } else if (!existsById && existsByName) {
        // If exists by name but has different ID (old format), we keep the old one
        // OR we could migrate it. For now, let's just NOT add a duplicate.
        // Ideally, we'd want to migrate to fixed IDs, but that's complex since we just cleaned up.
        // The cleanup logic below handles merging by name, so we should be good.
      }
    }
  }

  /// Categorías por defecto retiradas del set inicial.
  ///
  /// El set inicial pasa a ser "3 gastos + 3 ingresos" (Hogar, Comida y
  /// Transfermóvil como `both` cuentan para ambos; Salario y Negocio para
  /// ingresos). Las retiradas se borran de instalaciones previas SOLO si
  /// ningún movimiento ni un recurrente las referencia, para no romper datos.
  static const List<String> _retiredDefaultCategoryIds = [
    'cat_transport',
    'cat_health',
    'cat_entertainment',
    'cat_rent',
    'cat_gifts',
    'cat_investment',
    'cat_other_income',
  ];

  Future<void> _removeRetiredDefaultCategories() async {
    for (final String id in _retiredDefaultCategoryIds) {
      final Object? catKey = _categoryBox.keys.firstWhere(
        (k) => _categoryBox.get(k)?.id == id,
        orElse: () => null,
      );
      if (catKey == null) continue;

      final bool referenced =
          _transactionBox.values.any((t) => t.categoryId == id) ||
          _recurringBox.values.any((r) => r.categoryId == id);
      if (referenced) continue;

      await _categoryBox.delete(catKey);
    }
    _categories = _categoryBox.values.toList().cast<Category>();
  }

  Future<void> _cleanupDuplicateCategories() async {
    final allCategories = _categoryBox.values.toList();
    final Map<String, List<Category>> byName = {};

    for (var cat in allCategories) {
      byName.putIfAbsent(cat.name, () => []).add(cat);
    }

    for (var entry in byName.entries) {
      if (entry.value.length > 1) {
        // We have duplicates!
        final duplicates = entry.value;

        // Pick a survivor.
        // Preference:
        // 1. One with a "fixed" ID (starts with 'cat_' or 'transfer_')
        // 2. The first one found
        final survivor = duplicates.firstWhere(
          (c) => c.id.startsWith('cat_') || c.id.startsWith('transfer_'),
          orElse: () => duplicates.first,
        );

        final toDelete = duplicates.where((c) => c.id != survivor.id).toList();

        for (var victim in toDelete) {
          // 1. Reassign Transactions
          final victimTransactions = _transactionBox.values
              .where((t) => t.categoryId == victim.id)
              .toList();

          for (var tx in victimTransactions) {
            // Create a copy with new category ID
            final updatedTx = InternalTransaction(
              id: tx.id,
              amount: tx.amount,
              title: tx.title,
              date: tx.date,
              categoryId: survivor.id, // Reassign
              currency: tx.currency,
              cardId: tx.cardId,
              receiptImageFileName: tx.receiptImageFileName,
            );
            // Find key to update in Hive (assuming auto-increment keys or similar, but we iterate values)
            // We need the key. Hive 'values' doesn't give keys directly.
            // We have to find key by object or ID.
            // Since we don't have the key easily, valid approach:
            // Map keys to values.
            final key = _transactionBox.keys.firstWhere(
              (k) => _transactionBox.get(k)?.id == tx.id,
              orElse: () => null,
            );
            if (key != null) {
              await _transactionBox.put(key, updatedTx);
            }
          }

          // 2. Delete Category
          final catKey = _categoryBox.keys.firstWhere(
            (k) => _categoryBox.get(k)?.id == victim.id,
            orElse: () => null,
          );
          if (catKey != null) {
            await _categoryBox.delete(catKey);
          }
        }
      }
    }

    // Refresh local list
    _categories = _categoryBox.values.toList().cast<Category>();
  }

  // --- Getters ---

  double getTotalBalance(String currency) {
    // Sum of all available cards of that currency. Locked accounts keep their
    // data but do not participate in totals until the license is active.
    return cards
        .where((c) => c.currency == currency)
        .fold(0.0, (sum, item) => sum + item.balance);
  }

  /// Suma el saldo de todas las tarjetas disponibles en la moneda principal.
  ///
  /// Cada saldo se convierte con las tasas configuradas por el usuario. Si una
  /// moneda no tiene un camino de conversión, se conserva su valor tal cual,
  /// igual que en [convertCurrency].
  double getTotalBalanceInMainCurrency() {
    return cards.fold(
      0.0,
      (sum, card) =>
          sum + convertCurrency(card.balance, card.currency, _mainCurrency),
    );
  }

  bool _isAccessibleTransaction(InternalTransaction transaction) {
    final String? cardId = transaction.cardId;
    return cardId == null || !_blockedCardIds.contains(cardId);
  }

  /// Gastos del mes de las cuentas disponibles, convertidos a la moneda
  /// principal.
  ///
  /// [cardId] permite limitar la suma a una sola cuenta sin cambiar la moneda
  /// de destino.
  double getSpentThisMonthInMainCurrency({String? cardId}) {
    final DateTime now = DateTime.now();
    return _transactions
        .where(
          (t) =>
              _isAccessibleTransaction(t) &&
              (cardId == null || t.cardId == cardId) &&
              t.amount < 0 &&
              t.date.month == now.month &&
              t.date.year == now.year,
        )
        .fold(
          0.0,
          (sum, item) =>
              sum +
              convertCurrency(item.amount.abs(), item.currency, _mainCurrency),
        );
  }

  /// Ingresos del mes de las cuentas disponibles, convertidos a la moneda
  /// principal.
  ///
  /// [cardId] permite limitar la suma a una sola cuenta sin cambiar la moneda
  /// de destino.
  double getIncomeThisMonthInMainCurrency({String? cardId}) {
    final DateTime now = DateTime.now();
    return _transactions
        .where(
          (t) =>
              _isAccessibleTransaction(t) &&
              (cardId == null || t.cardId == cardId) &&
              t.amount > 0 &&
              t.date.month == now.month &&
              t.date.year == now.year,
        )
        .fold(
          0.0,
          (sum, item) =>
              sum + convertCurrency(item.amount, item.currency, _mainCurrency),
        );
  }

  double getSpentThisMonth(String currency, {String? cardId}) {
    final cacheKey = "${currency}_${cardId ?? 'all'}";
    if (_spentCache.containsKey(cacheKey)) {
      return _spentCache[cacheKey]!;
    }

    final now = DateTime.now();
    final spent = _transactions
        .where(
          (t) =>
              _isAccessibleTransaction(t) &&
              t.currency == currency &&
              (cardId == null ||
                  t.cardId == cardId) && // Filter by card if provided
              t.amount < 0 &&
              t.date.month == now.month &&
              t.date.year == now.year,
        )
        .fold(0.0, (sum, item) => sum + item.amount.abs());

    _spentCache[cacheKey] = spent;
    return spent;
  }

  /// Gasto del mes en [categoryId], convertido a la moneda principal.
  ///
  /// Los presupuestos de categoría no guardan moneda, así que el gasto se
  /// normaliza a [_mainCurrency] (igual que el resto de totales del proveedor)
  /// para no sumar CUP, USD y EUR como si valieran lo mismo.
  double getSpentForCategoryThisMonth(String categoryId) {
    final now = DateTime.now();
    return _transactions
        .where(
          (t) =>
              _isAccessibleTransaction(t) &&
              t.categoryId == categoryId &&
              t.amount < 0 &&
              t.date.month == now.month &&
              t.date.year == now.year,
        )
        .fold(
          0.0,
          (sum, item) =>
              sum +
              convertCurrency(item.amount.abs(), item.currency, _mainCurrency),
        );
  }

  static const String _savingGoalAlertStateKey = 'saving_goal_alert_state';

  Future<void> _maybeNotifySavingsGoalMilestone(
    SavingGoal before,
    SavingGoal after,
  ) async {
    if (!_notificationsEnabled) return;
    final int level = after.milestoneLevel;
    if (level == 0) return;
    // Solo notifica cuando el cambio cruza un nuevo hito respecto al estado
    // previo (evita avisos retroactivos al editar una meta ya avanzada).
    if (level <= before.milestoneLevel) return;

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> state = _decodeBudgetAlertStateFromKey(
      prefs,
      _savingGoalAlertStateKey,
    );
    // Se guarda el mayor nivel notificado por meta (sin reinicio mensual).
    final dynamic rawPrev = state[after.id];
    final int notifiedLevel = rawPrev is int
        ? rawPrev
        : int.tryParse(rawPrev?.toString() ?? '') ?? 0;
    if (level <= notifiedLevel) return;

    state[after.id] = level;
    await prefs.setString(_savingGoalAlertStateKey, jsonEncode(state));

    final String langCode = _currentLocale?.languageCode ?? 'es';
    String currencySymbol = after.currency;
    for (final c in availableCurrencies) {
      if (c.code == after.currency) {
        currencySymbol = c.symbol;
        break;
      }
    }
    await _notificationService.showSavingsGoalMilestone(
      langCode: langCode,
      goalId: after.id,
      goalName: after.name,
      percent: after.progressPercent,
      saved: after.currentAmount,
      target: after.targetAmount,
      currencySymbol: currencySymbol,
      level: level,
    );
  }

  Map<String, dynamic> _decodeBudgetAlertStateFromKey(
    SharedPreferences prefs,
    String key,
  ) {
    final String? raw = prefs.getString(key);
    if (raw == null) return <String, dynamic>{};
    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {}
    return <String, dynamic>{};
  }

  /// Publica una notificación persistente cuando el gasto del mes en
  /// [categoryId] alcanza el 80 % o el 100 % de su presupuesto.
  ///
  /// Solo se muestra una vez por nivel y por mes: el estado se guarda en
  /// `SharedPreferences` con el período (`yyyy-M`) incluido, de modo que al
  /// cambiar de mes las alertas vuelven a estar disponibles sin limpieza
  /// manual. No hace nada si las notificaciones o las alertas de presupuesto
  /// están desactivadas.
  Future<void> _maybeNotifyBudgetExceeded(String categoryId) async {
    if (!_notificationsEnabled || !_budgetAlertsEnabled) return;

    final int index = _categories.indexWhere((c) => c.id == categoryId);
    if (index == -1) return;

    final Category category = _categories[index];
    final double? budget = category.monthlyBudget;
    if (budget == null || budget <= 0) return;

    final double spent = getSpentForCategoryThisMonth(categoryId);
    if (spent < budget * 0.8) return;

    final int level = spent >= budget ? 100 : 80;
    final DateTime now = DateTime.now();
    final String period = '${now.year}-${now.month}';

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Map<String, dynamic> state = _decodeBudgetAlertState(prefs);
    final String? previous = state[categoryId] as String?;
    // Solo se notifica cuando se cruza un nivel nuevo (80 -> 100).
    if (!BudgetAlertState.isNewLevel(
      previous: previous,
      period: period,
      level: level,
    )) {
      return;
    }

    state[categoryId] = BudgetAlertState.entryFor(now: now, level: level);
    await prefs.setString(_budgetAlertStateKey, jsonEncode(state));

    final String langCode = _currentLocale?.languageCode ?? 'es';
    await _notificationService.showBudgetAlert(
      langCode: langCode,
      categoryId: categoryId,
      categoryName: _localizedCategoryName(category, langCode),
      spent: spent,
      budget: budget,
      exceeded: level >= 100,
    );
  }

  /// Nombre de la categoría en el idioma activo.
  ///
  /// Las categorías por defecto guardan su nombre en español en Hive y la
  /// interfaz las traduce por el id (`cat_food`); la notificación debe usar el
  /// mismo texto que la pantalla. Las categorías creadas por el usuario no
  /// tienen clave de traducción y conservan su nombre.
  String _localizedCategoryName(Category category, String langCode) {
    if (!category.id.startsWith('cat_')) return category.name;
    final String translated = AppLocalizations.getString(langCode, category.id);
    return translated == category.id ? category.name : translated;
  }

  Map<String, dynamic> _decodeBudgetAlertState(SharedPreferences prefs) {
    final String? raw = prefs.getString(_budgetAlertStateKey);
    if (raw == null || raw.isEmpty) return <String, dynamic>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {
      // Estado corrupto: se descarta y las alertas vuelven a evaluarse.
    }
    return <String, dynamic>{};
  }

  double getIncomeThisMonth(String currency, {String? cardId}) {
    final cacheKey = "${currency}_${cardId ?? 'all'}";
    if (_incomeCache.containsKey(cacheKey)) {
      return _incomeCache[cacheKey]!;
    }

    final now = DateTime.now();
    final income = _transactions
        .where(
          (t) =>
              _isAccessibleTransaction(t) &&
              t.currency == currency &&
              (cardId == null ||
                  t.cardId == cardId) && // Filter by card if provided
              t.amount > 0 &&
              t.date.month == now.month &&
              t.date.year == now.year,
        )
        .fold(0.0, (sum, item) => sum + item.amount);

    _incomeCache[cacheKey] = income;
    return income;
  }

  Future<void> setChartType(String type) async {
    _chartType = type;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('chart_type', type);
  }

  // --- Currency ---

  Future<void> setMainCurrency(String code) async {
    final String next = code.trim().toUpperCase();
    _mainCurrency = next.isEmpty ? 'CUP' : next;
    _rebuildExchangeRates();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('main_currency', _mainCurrency);
    await prefs.setString('exchange_rates', jsonEncode(_exchangeRates));
  }

  Future<void> addCustomCurrency(Currency currency) async {
    // Check if code exists
    if (_customCurrencies.any((c) => c.code == currency.code) ||
        ['CUP', 'USD', 'EUR', 'MLC'].contains(currency.code)) {
      throw 'Currency already exists';
    }

    _customCurrencies.add(currency);
    await _saveCustomCurrencies();
    notifyListeners();
  }

  bool isCurrencyInUse(String currencyCode) {
    return _cards.any((card) => card.currency == currencyCode);
  }

  Future<void> deleteCustomCurrency(String code) async {
    if (isCurrencyInUse(code)) {
      throw 'Currency In Use';
    }

    final String deletedCode = code.trim().toUpperCase();
    _customCurrencies.removeWhere((c) => c.code == code);

    // If deleted currency was selected as main, revert to CUP
    if (_mainCurrency == deletedCode) {
      _mainCurrency = 'CUP';
    }

    // Las tasas de una moneda eliminada ya no tienen sentido.
    _currencyConversions.removeWhere(
      (CurrencyConversion c) =>
          c.fromCode == deletedCode || c.toCode == deletedCode,
    );
    _rebuildExchangeRates();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('main_currency', _mainCurrency);
    await _saveCustomCurrencies();
    await _persistExchangeRates();
    notifyListeners();
  }

  Future<void> editCustomCurrency(String oldCode, Currency newCurrency) async {
    // If code is changing, check for conflict with existing
    if (oldCode != newCurrency.code) {
      if (_customCurrencies.any((c) => c.code == newCurrency.code) ||
          ['CUP', 'USD', 'EUR', 'MLC'].contains(newCurrency.code)) {
        throw 'Currency Code Exists';
      }

      // Also check if old code is in use (prevent code change if in use)
      // Or technically we could update all cards, but user requested restriction.
      if (isCurrencyInUse(oldCode)) {
        throw 'Currency In Use';
      }
    }

    final index = _customCurrencies.indexWhere((c) => c.code == oldCode);
    if (index != -1) {
      _customCurrencies[index] = newCurrency;

      final String oldUpper = oldCode.trim().toUpperCase();
      final String newUpper = newCurrency.code.trim().toUpperCase();
      if (oldUpper != newUpper) {
        for (int i = 0; i < _currencyConversions.length; i++) {
          final CurrencyConversion c = _currencyConversions[i];
          if (c.fromCode == oldUpper || c.toCode == oldUpper) {
            _currencyConversions[i] = CurrencyConversion(
              fromCode: c.fromCode == oldUpper ? newUpper : c.fromCode,
              toCode: c.toCode == oldUpper ? newUpper : c.toCode,
              rate: c.rate,
            );
          }
        }
        _rebuildExchangeRates();
        await _persistExchangeRates();
      }

      await _saveCustomCurrencies();
      notifyListeners();
    }
  }

  Future<void> _saveCustomCurrencies() async {
    final prefs = await SharedPreferences.getInstance();
    final List<String> jsonList = _customCurrencies
        .map((c) => jsonEncode(c.toJson()))
        .toList();
    await prefs.setStringList('custom_currencies', jsonList);
  }

  // --- Banks ---

  List<String> _customBanks = [];
  List<String> get customBanks => _customBanks;

  List<String> get availableBanks {
    final defaults = [
      'VISA',
      'MasterCard',
      'Metropolitano',
      'BPA',
      'BANDEC',
      'American Express',
    ];
    return [...defaults, ..._customBanks];
  }

  Future<void> addCustomBank(String name) async {
    if (availableBanks.contains(name)) {
      throw 'Bank already exists';
    }
    _customBanks.add(name);
    await _saveCustomBanks();
    notifyListeners();
  }

  bool isBankInUse(String name) {
    return _cards.any((card) => card.bankName == name);
  }

  Future<void> deleteCustomBank(String name) async {
    if (isBankInUse(name)) {
      throw 'Bank In Use';
    }
    _customBanks.remove(name);
    await _saveCustomBanks();
    notifyListeners();
  }

  Future<void> editCustomBank(String oldName, String newName) async {
    if (oldName != newName) {
      if (availableBanks.contains(newName)) {
        throw 'Bank Name Exists';
      }
      if (isBankInUse(oldName)) {
        throw 'Bank In Use';
      }
    }

    final index = _customBanks.indexOf(oldName);
    if (index != -1) {
      _customBanks[index] = newName;
      await _saveCustomBanks();
      notifyListeners();
    }
  }

  Future<void> _saveCustomBanks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('custom_banks', _customBanks);
  }

  // --- Theme ---
  /// Tema por defecto de la aplicación: oscuro.
  ///
  /// Sólo se respeta otro valor si el usuario lo ha elegido explícitamente
  /// (se guarda en `theme_mode`). En una instalación nueva la app arranca en
  /// oscuro.
  ThemeMode _themeMode = ThemeMode.dark;
  ThemeMode get themeMode => _themeMode;

  /// `true` si el tema oscuro se activa y desactiva según un horario.
  bool _darkModeScheduleEnabled = false;
  bool get darkModeScheduleEnabled => _darkModeScheduleEnabled;

  /// Minutos desde medianoche en que empieza el modo oscuro programado.
  int _darkModeStartMinutes = 19 * 60;
  int get darkModeStartMinutes => _darkModeStartMinutes;

  /// Minutos desde medianoche en que termina el modo oscuro programado.
  int _darkModeEndMinutes = 7 * 60;
  int get darkModeEndMinutes => _darkModeEndMinutes;

  Timer? _darkModeTimer;

  /// Cambia el tema manualmente.
  ///
  /// Elegir un tema a mano desactiva la programación automática: si el usuario
  /// acaba de decidir cómo quiere ver la app, el horario no debe revertirlo al
  /// minuto siguiente.
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    final bool hadSchedule = _darkModeScheduleEnabled;
    _darkModeScheduleEnabled = false;
    _darkModeTimer?.cancel();
    _darkModeTimer = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.toString());
    if (hadSchedule) {
      await prefs.setBool('dark_mode_schedule_enabled', false);
    }
  }

  /// Activa o desactiva la programación del tema oscuro.
  Future<void> setDarkModeScheduleEnabled(bool enabled) async {
    _darkModeScheduleEnabled = enabled;
    if (enabled) {
      _applyScheduledTheme();
      _startDarkModeScheduler();
    } else {
      _darkModeTimer?.cancel();
      _darkModeTimer = null;
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode_schedule_enabled', enabled);
  }

  /// Guarda el horario (minutos desde medianoche) del modo oscuro.
  Future<void> setDarkModeSchedule(int startMinutes, int endMinutes) async {
    _darkModeStartMinutes = startMinutes.clamp(0, 1439);
    _darkModeEndMinutes = endMinutes.clamp(0, 1439);
    if (_darkModeScheduleEnabled) {
      _applyScheduledTheme();
      _startDarkModeScheduler();
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('dark_mode_start_minutes', _darkModeStartMinutes);
    await prefs.setInt('dark_mode_end_minutes', _darkModeEndMinutes);
  }

  /// `true` si la hora actual cae dentro de la franja de modo oscuro.
  bool get isWithinDarkModeSchedule {
    final DateTime now = DateTime.now();
    return isWithinSchedule(
      currentMinutes: now.hour * 60 + now.minute,
      startMinutes: _darkModeStartMinutes,
      endMinutes: _darkModeEndMinutes,
    );
  }

  /// Indica si [currentMinutes] cae dentro de la franja de modo oscuro.
  ///
  /// La franja puede cruzar medianoche (por ejemplo, de 19:00 a 07:00). Si
  /// inicio y fin coinciden se interpreta como «todo el día oscuro». Es una
  /// función pura para poder probar el cálculo sin depender del reloj real.
  static bool isWithinSchedule({
    required int currentMinutes,
    required int startMinutes,
    required int endMinutes,
  }) {
    if (startMinutes == endMinutes) return true;
    if (startMinutes < endMinutes) {
      return currentMinutes >= startMinutes && currentMinutes < endMinutes;
    }
    return currentMinutes >= startMinutes || currentMinutes < endMinutes;
  }

  /// Aplica el tema que corresponde al horario sin tocar la preferencia
  /// manual guardada.
  void _applyScheduledTheme() {
    if (!_darkModeScheduleEnabled) return;
    final ThemeMode desired = isWithinDarkModeSchedule
        ? ThemeMode.dark
        : ThemeMode.light;
    if (_themeMode != desired) {
      _themeMode = desired;
      notifyListeners();
    }
  }

  /// (Re)inicia el temporizador que revisa el horario cada minuto.
  void _startDarkModeScheduler() {
    _darkModeTimer?.cancel();
    if (!_darkModeScheduleEnabled) return;
    _applyScheduledTheme();
    _darkModeTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _applyScheduledTheme(),
    );
  }

  @override
  void dispose() {
    _darkModeTimer?.cancel();
    super.dispose();
  }

  // --- Metas de ahorro ---

  /// Metas del usuario, ordenadas por fecha de creación (más recientes
  /// primero).
  List<SavingGoal> get savingGoals =>
      List<SavingGoal>.unmodifiable(_savingGoals);

  /// Crea una meta de ahorro.
  Future<SavingGoal> addSavingGoal({
    required String name,
    required double targetAmount,
    required String currency,
    DateTime? deadline,
    int colorValue = 0xFF22C55E,
  }) async {
    final SavingGoal goal = SavingGoal(
      id: _uuid.v4(),
      name: name.trim(),
      targetAmount: targetAmount,
      currentAmount: 0,
      currency: currency,
      deadline: deadline,
      createdAt: DateTime.now(),
      colorValue: colorValue,
    );
    await _savingGoalBox.add(goal);
    _savingGoals = <SavingGoal>[goal, ..._savingGoals];
    notifyListeners();
    return goal;
  }

  /// Actualiza los datos editables de una meta existente.
  Future<void> updateSavingGoal(SavingGoal goal) async {
    final int index = _savingGoals.indexWhere((g) => g.id == goal.id);
    if (index == -1) return;
    final SavingGoal before = _savingGoals[index];
    await _savingGoalBox.putAt(index, goal);
    _savingGoals[index] = goal;
    notifyListeners();
    await _maybeNotifySavingsGoalMilestone(before, goal);
  }

  /// Añade (o retira, con [amount] negativo) dinero de una meta.
  ///
  /// El importe nunca deja la meta por debajo de cero.
  Future<void> contributeToSavingGoal(String goalId, double amount) async {
    final int index = _savingGoals.indexWhere((g) => g.id == goalId);
    if (index == -1 || !amount.isFinite) return;
    final SavingGoal goal = _savingGoals[index];
    final double next = (goal.currentAmount + amount).clamp(
      0.0,
      double.infinity,
    );
    final SavingGoal updated = goal.copyWith(currentAmount: next);
    await _savingGoalBox.putAt(index, updated);
    _savingGoals[index] = updated;
    notifyListeners();
    await _maybeNotifySavingsGoalMilestone(goal, updated);
  }

  // Las metas de ahorro solo se crean y se editan: no existe una operación de
  // borrado para que el usuario no pueda eliminarlas por accidente.

  // --- Patrimonio neto ---

  /// Fotos mensuales del patrimonio neto, de más antigua a más reciente.
  List<NetWorthSnapshot> get netWorthSnapshots {
    final List<NetWorthSnapshot> copy = List<NetWorthSnapshot>.from(
      _netWorthSnapshots,
    );
    copy.sort((a, b) => a.monthKey.compareTo(b.monthKey));
    return List<NetWorthSnapshot>.unmodifiable(copy);
  }

  /// Guarda la foto del mes actual.
  ///
  /// Si ya existe un registro para [date] (mismo mes) se actualiza en lugar de
  /// duplicarlo, de modo que el gráfico siempre muestra un punto por mes.
  /// Devuelve `true` si se guardó/actualizó la foto.
  Future<bool> recordNetWorthSnapshot(double value, {DateTime? date}) async {
    if (!value.isFinite) return false;
    final DateTime when = date ?? DateTime.now();
    final String monthKey = NetWorthSnapshot.monthKeyFor(when);
    final int index = _netWorthSnapshots.indexWhere(
      (s) => s.monthKey == monthKey,
    );
    if (index != -1) {
      final NetWorthSnapshot existing = _netWorthSnapshots[index];
      // Evita escrituras/sync innecesarios en cada apertura.
      if ((existing.value - value).abs() < 0.01) return false;
    }
    final NetWorthSnapshot snapshot = NetWorthSnapshot(
      monthKey: monthKey,
      value: value,
      recordedAt: when,
    );
    if (index == -1) {
      await _netWorthBox.add(snapshot);
      _netWorthSnapshots = <NetWorthSnapshot>[..._netWorthSnapshots, snapshot];
    } else {
      await _netWorthBox.putAt(index, snapshot);
      _netWorthSnapshots[index] = snapshot;
    }
    // Se conservan los últimos 10 años como máximo.
    //
    // El recorte debe borrar por la clave real de la caja, no por las claves
    // 0..removeCount-1: tras pullNow/restauración la caja se reconstruye con
    // `addAll` en el orden arbitrario en que llegaron las filas de la nube
    // (`jsonb_agg` sin ORDER BY), así que la posición en disco ya no coincide
    // con el orden en memoria. Se conservan los 120 monthKey más recientes
    // (ordenados) y se eliminan las claves de los más antiguos.
    if (_netWorthSnapshots.length > 120) {
      _netWorthSnapshots.sort((a, b) => a.monthKey.compareTo(b.monthKey));
      final int removeCount = _netWorthSnapshots.length - 120;
      final Set<String> toRemove = <String>{
        for (int i = 0; i < removeCount; i++)
          _netWorthSnapshots[i].monthKey,
      };
      final List<dynamic> keysToRemove = <dynamic>[
        for (final dynamic key in _netWorthBox.keys.toList())
          if (toRemove.contains(
            _netWorthBox.get(key)?.monthKey,
          ))
          key,
      ];
      if (keysToRemove.isNotEmpty) {
        await _netWorthBox.deleteAll(keysToRemove);
      }
      _netWorthSnapshots = _netWorthSnapshots.sublist(removeCount);
    }
    notifyListeners();
    return true;
  }

  // --- Biometrics ---

  Future<bool> authenticate() async {
    try {
      final bool didAuthenticate = await auth.authenticate(
        localizedReason: 'Por favor autentícate para acceder a CashRapido',
      );
      return didAuthenticate;
    } catch (e) {
      if (kDebugMode) {
        print("Auth Error: $e");
      }
      return false;
    }
  }

  Future<void> setBiometricsEnabled(bool enabled) async {
    _biometricsEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('biometrics_enabled', enabled);
  }

  // --- PIN & Password ---

  String _hashString(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  Future<void> setAppPin(String pin) async {
    _appPinHash = _hashString(pin);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_pin_hash', _appPinHash!);
  }

  Future<void> clearAppPin() async {
    _appPinHash = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('app_pin_hash');
  }

  bool validatePin(String pin) {
    if (_appPinHash == null) return true; // No PIN set
    return _hashString(pin) == _appPinHash;
  }

  Future<void> setAppPassword(String password) async {
    _appPasswordHash = _hashString(password);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_password_hash', _appPasswordHash!);
  }

  Future<void> clearAppPassword() async {
    _appPasswordHash = null;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('app_password_hash');
  }

  bool validatePassword(String password) {
    if (_appPasswordHash == null) return true; // No password set
    return _hashString(password) == _appPasswordHash;
  }

  // --- Notifications ---

  Future<bool> setNotificationsEnabled(bool enabled) async {
    // Request permissions if enabling
    if (enabled) {
      final granted = await _notificationService.requestPermissions();
      if (!granted) {
        // Permission denied, don't enable
        return false;
      }
      await _notificationService.scheduleAllNotifications(
        _currentLocale?.languageCode ?? 'es',
        dailyReminderEnabled: _dailyReminderEnabled,
        dailyReminderHour: _dailyReminderHour,
        dailyReminderMinute: _dailyReminderMinute,
        tipsEnabled: _tipsEnabled,
      );
    } else {
      await _notificationService.cancelAllNotifications();
    }

    _notificationsEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('notifications_enabled', enabled);
    return _notificationsEnabled;
  }

  /// Consulta (sin solicitar) si el sistema operativo permite publicar
  /// notificaciones. Devuelve `null` si no se puede determinar.
  Future<bool?> systemNotificationsEnabled() =>
      _notificationService.areNotificationsEnabled();

  // --- Export ---

  Future<String> exportToExcel({
    List<dynamic> businesses = const [],
    List<dynamic> products = const [],
    List<dynamic> sales = const [],
    List<dynamic> businessExpenses = const [],
  }) async {
    return await _exportService.exportToExcel(
      transactions: _transactions,
      categories: _categories,
      cards: _cards,
      exchangeRates: _exchangeRates,
      mainCurrency: _mainCurrency,
      currencyConversions: _currencyConversions,
      businesses: businesses,
      products: products,
      sales: sales,
      businessExpenses: businessExpenses,
    );
  }

  Future<String> exportToPDF({
    List<dynamic> businesses = const [],
    List<dynamic> products = const [],
    List<dynamic> sales = const [],
    List<dynamic> businessExpenses = const [],
  }) async {
    return await _exportService.exportToPDF(
      transactions: _transactions,
      categories: _categories,
      cards: _cards,
      exchangeRates: _exchangeRates,
      mainCurrency: _mainCurrency,
      currencyConversions: _currencyConversions,
      businesses: businesses,
      products: products,
      sales: sales,
      businessExpenses: businessExpenses,
    );
  }

  Future<void> shareFile(String filePath) async {
    await _exportService.shareFile(filePath);
  }

  // --- Google Drive Backup ---
  final DriveService _driveService = DriveService();
  bool _isSyncing = false;
  bool get isSyncing => _isSyncing;

  String? _cachedGoogleDisplayName;
  String? _cachedGoogleEmail;
  String? _cachedGooglePhotoUrl;
  String? _cachedGooglePhotoPath;
  Uint8List? _cachedGooglePhotoBytes;
  bool _cachedGoogleIsConnected = false;

  /// Foto de perfil cacheada y lista para mostrarse sin conexión.
  Uint8List? get googleProfilePhotoBytes => _cachedGooglePhotoBytes;

  GoogleSignInAccount? get currentUser {
    final live = _driveService.currentUser;
    if (live != null) return live;
    if (_cachedGoogleIsConnected && _cachedGoogleEmail != null) {
      return CachedGoogleAccount(
        displayName: _cachedGoogleDisplayName,
        email: _cachedGoogleEmail!,
        photoUrl: _cachedGooglePhotoUrl,
      );
    }
    return null;
  }

  DateTime? _lastBackupDate;
  DateTime? get lastBackupDate => _lastBackupDate;

  Future<void> _persistGoogleProfile(GoogleSignInAccount? account) async {
    if (account == null) return;
    final prefs = await SharedPreferences.getInstance();
    final String? previousEmail = _cachedGoogleEmail;
    final String? previousUrl = prefs.getString('google_user_photo_url');

    // Si se cambió de cuenta, no se debe mostrar la foto de la cuenta anterior
    // mientras se descarga la nueva.
    if (previousEmail != account.email) {
      await _deleteCachedGoogleProfilePhoto(prefs);
    }

    _cachedGoogleDisplayName = account.displayName;
    _cachedGoogleEmail = account.email;
    _cachedGooglePhotoUrl = account.photoUrl;
    _cachedGoogleIsConnected = true;

    if (account.displayName != null && account.displayName!.isNotEmpty) {
      await prefs.setString('google_user_display_name', account.displayName!);
    }
    await prefs.setString('google_user_email', account.email);
    if (account.photoUrl != null && account.photoUrl!.isNotEmpty) {
      await prefs.setString('google_user_photo_url', account.photoUrl!);
    } else {
      await prefs.remove('google_user_photo_url');
    }
    await prefs.setBool('google_user_is_connected', true);

    // Cachea la foto en disco para que esté disponible sin conexión y sin
    // parpadear al reabrir la app.
    if (account.photoUrl != null && account.photoUrl!.isNotEmpty) {
      final bool needsRefresh =
          _cachedGooglePhotoPath == null ||
          !File(_cachedGooglePhotoPath!).existsSync() ||
          previousUrl != account.photoUrl;
      if (needsRefresh) {
        unawaited(_cacheGoogleProfilePhoto(account.photoUrl!, account.email));
      }
    } else {
      await _deleteCachedGoogleProfilePhoto(prefs);
    }
  }

  Future<void> _cacheGoogleProfilePhoto(String photoUrl, String email) async {
    if (kIsWeb) return;
    try {
      final response = await http
          .get(Uri.parse(photoUrl))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) return;

      // Si mientras se descargaba se cambió de cuenta, se descarta la imagen.
      if (_cachedGoogleEmail != email) return;

      final dir = await getApplicationSupportDirectory();
      final String signature = sha256.convert(utf8.encode(photoUrl)).toString();
      final file = File(
        p.join(dir.path, 'google_profile_avatar_$signature.jpg'),
      );
      await file.writeAsBytes(response.bodyBytes, flush: true);

      // La sesión pudo cerrarse mientras se escribía la imagen.
      if (_cachedGoogleEmail != email) {
        try {
          await file.delete();
        } catch (_) {}
        return;
      }

      final String? previousPath = _cachedGooglePhotoPath;
      _cachedGooglePhotoPath = file.path;
      _cachedGooglePhotoBytes = response.bodyBytes;
      if (previousPath != null &&
          previousPath.isNotEmpty &&
          previousPath != file.path) {
        try {
          final oldFile = File(previousPath);
          if (await oldFile.exists()) await oldFile.delete();
        } catch (_) {}
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('google_user_photo_path', file.path);
      notifyListeners();
    } catch (_) {
      // Sin red o fallo de descarga: se conserva la caché anterior.
    }
  }

  Future<void> _deleteCachedGoogleProfilePhoto(SharedPreferences prefs) async {
    final path =
        _cachedGooglePhotoPath ?? prefs.getString('google_user_photo_path');
    _cachedGooglePhotoPath = null;
    _cachedGooglePhotoBytes = null;
    await prefs.remove('google_user_photo_path');
    if (path != null && path.isNotEmpty && !kIsWeb) {
      try {
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
  }

  /// Guarda el perfil de la cuenta con la que se acaba de entrar.
  ///
  /// La autenticación es única (app y Drive comparten sesión de Google), así
  /// que al entrar ya hay cuenta: se cachea para mostrarla al instante y sin
  /// conexión en el siguiente arranque.
  Future<void> syncGoogleProfile() async {
    final GoogleSignInAccount? account = _driveService.currentUser;
    if (account == null) return;
    await _persistGoogleProfile(account);
    notifyListeners();
  }

  Future<void> signOutFromGoogle() async {
    await _driveService.signOut();
    _cachedGoogleDisplayName = null;
    _cachedGoogleEmail = null;
    _cachedGooglePhotoUrl = null;
    _cachedGoogleIsConnected = false;
    _lastBackupDate = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('google_user_display_name');
    await prefs.remove('google_user_email');
    await prefs.remove('google_user_photo_url');
    await prefs.setBool('google_user_is_connected', false);
    await _deleteCachedGoogleProfilePhoto(prefs);

    notifyListeners();
  }

  /// Restaura la sesión de Google Drive al abrir la app.
  ///
  /// Se ejecuta con un timeout de 4 segundos para no bloquear la app si
  /// el dispositivo está offline o con señal deficiente. Si no hay conexión,
  /// se conserva el perfil en caché para seguir mostrando los datos del usuario.
  Future<void> _restoreDriveSession() async {
    if (kIsWeb) return;
    try {
      final account = await _driveService.restoreSession().timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
      if (account != null) {
        await _persistGoogleProfile(account);
        await _checkLastBackup().timeout(
          const Duration(seconds: 4),
          onTimeout: () => null,
        );
      }
    } catch (e) {
      if (kDebugMode) print('Drive session restore error: $e');
    } finally {
      notifyListeners();
    }
  }

  Future<void> _checkLastBackup() async {
    _lastBackupDate = await _driveService.getLastBackupDate();
    notifyListeners();
  }

  Future<void> backupToCloud() async {
    if (!canSyncDrive) {
      throw Exception('La copia en Google Drive requiere el plan Enterprise.');
    }
    _isSyncing = true;
    notifyListeners();
    try {
      if (_driveService.currentUser == null) {
        final restored = await _driveService.restoreSession();
        if (restored != null) {
          await _persistGoogleProfile(restored);
        }
      }
      await _driveService.backupData();
      await _checkLastBackup();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> restoreFromCloud() async {
    if (!canSyncDrive) {
      throw Exception('La copia en Google Drive requiere el plan Enterprise.');
    }
    _isSyncing = true;
    notifyListeners();
    try {
      if (_driveService.currentUser == null) {
        final restored = await _driveService.restoreSession();
        if (restored != null) {
          await _persistGoogleProfile(restored);
        }
      }
      await _closeBoxes();
      await _driveService.restoreData();
      await _openBoxes();
    } catch (e) {
      if (!_transactionBox.isOpen) await _openBoxes();
      rethrow;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  // --- Local Backup & Restore ---
  final BackupService _backupService = BackupService();

  Future<void> backupToLocal() async {
    if (!canBackupLocal) {
      throw Exception('Las copias de seguridad requieren un plan de pago.');
    }
    try {
      final file = await _backupService.createBackup();
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(file.path)],
          text: 'Copia de Seguridad CashRapido',
        ),
      );
    } catch (e) {
      print("Local Backup Error: $e");
      rethrow;
    }
  }

  /// Crea una copia local cifrada con la contraseña elegida por el usuario.
  ///
  /// La contraseña no se guarda: se usa sólo durante la generación del archivo
  /// y debe volver a introducirse al restaurar.
  Future<void> backupToLocalEncrypted(String password) async {
    if (!canBackupLocal) {
      throw Exception('Las copias de seguridad requieren un plan de pago.');
    }
    final file = await _backupService.createBackup(password: password);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(file.path)],
        text: 'Copia de Seguridad Cifrada CashRapido',
      ),
    );
  }

  /// Restaura una copia local seleccionada por el usuario.
  ///
  /// Devuelve `true` solo si se restauró una copia; `false` si el usuario
  /// canceló el selector de archivos. Antes devolvía `void` y la pantalla de
  /// Ajustes mostraba "restauración correcta" incluso al cancelar.
  Future<bool> restoreFromLocal() => _restoreFromLocalFile();

  /// Restaura una copia cifrada pidiendo la contraseña al usuario.
  Future<bool> restoreFromLocalEncrypted(String password) =>
      _restoreFromLocalFile(password: password);

  Future<bool> _restoreFromLocalFile({String? password}) async {
    try {
      final FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: password == null
            ? <String>['zip']
            : <String>['crbak', 'zip'],
      );

      if (result == null || result.files.single.path == null) {
        return false;
      }

      await _restoreBackupFile(
        File(result.files.single.path!),
        password: password,
      );
      return true;
    } catch (e) {
      print("Local Restore Error: $e");
      rethrow;
    }
  }

  /// Cierra las cajas, reemplaza los archivos y vuelve a abrirlas.
  Future<void> _restoreBackupFile(File file, {String? password}) async {
    _isSyncing = true;
    notifyListeners();
    try {
      await _closeBoxes();
      await _backupService.restoreBackup(file, password: password);
      await _openBoxes();
    } catch (e) {
      if (!_transactionBox.isOpen) await _openBoxes();
      rethrow;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _closeBoxes() async {
    Future<void> closeIfOpen(BoxBase box) async {
      if (box.isOpen) await box.close();
    }

    await closeIfOpen(_transactionBox);
    await closeIfOpen(_categoryBox);
    await closeIfOpen(_cardBox);
    await closeIfOpen(_recurringBox);
    await closeIfOpen(_notificationBox);
    await closeIfOpen(_savingGoalBox);
    await closeIfOpen(_netWorthBox);
    // El chat de IA se abre de forma perezosa y también entra en el backup.
    if (Hive.isBoxOpen('ai_chats')) {
      await Hive.box<ChatConversation>('ai_chats').close();
    }
  }

  Future<void> _openBoxes() async {
    _transactionBox = await Hive.openBox<InternalTransaction>('transactions');
    _categoryBox = await Hive.openBox<Category>('categories');
    _cardBox = await Hive.openBox<AccountCard>('cards');
    _recurringBox = await Hive.openBox<RecurringTransaction>(
      'recurring_transactions',
    );
    _notificationBox = await Hive.openBox<NotificationItem>('notifications');
    _savingGoalBox = await Hive.openBox<SavingGoal>('saving_goals');
    _netWorthBox = await Hive.openBox<NetWorthSnapshot>('net_worth_snapshots');
    CloudSyncService.registerBoxes(<String, Box<dynamic>>{
      'transactions': _transactionBox,
      'categories': _categoryBox,
      'cards': _cardBox,
      'recurring_transactions': _recurringBox,
      'notifications': _notificationBox,
      'saving_goals': _savingGoalBox,
      'net_worth_snapshots': _netWorthBox,
    });
    _fetchData();
  }

  /// Restablece los datos financieros del usuario en este dispositivo.
  ///
  /// Borra movimientos, cuentas, categorías y transacciones recurrentes, junto
  /// con las notificaciones y las conversaciones del asistente IA, y vuelve a
  /// crear las categorías y la cuenta por defecto.
  ///
  /// NO modifica la licencia, las preferencias, las credenciales ni las copias
  /// de seguridad en la nube: todo eso queda fuera del alcance de este
  /// restablecimiento y se conserva intacto.
  Future<void> resetAllData() async {
    // Solo se borran los recibos de los movimientos personales; los del
    // negocio viven en la misma carpeta y no deben tocarse.
    await ReceiptCloudService.deleteReceipts(
      _transactionBox.values.map(
        (InternalTransaction tx) => tx.receiptImageFileName,
      ),
    );

    await _transactionBox.clear();
    await _categoryBox.clear();
    await _cardBox.clear();
    await _recurringBox.clear();
    await _notificationBox.clear();
    await _savingGoalBox.clear();
    await _netWorthBox.clear();

    // El asistente IA guarda sus conversaciones en su propio box, que se abre
    // de forma perezosa desde su pantalla.
    if (Hive.isBoxOpen('ai_chats')) {
      await Hive.box<ChatConversation>('ai_chats').clear();
    } else {
      final Box<ChatConversation> chatBox =
          await Hive.openBox<ChatConversation>('ai_chats');
      await chatBox.clear();
    }

    await _seedDefaultCategories();

    _fetchData();
    notifyListeners();
  }

  Future<void> setLanguage(String languageCode) async {
    if (!['es', 'en', 'fr'].contains(languageCode)) return;

    _currentLocale = Locale(languageCode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_language', languageCode);
    notifyListeners();
  }

  Future<void> setAIChatEnabled(bool enabled) async {
    _aiChatEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ai_chat_enabled', enabled);
    notifyListeners();
  }

  Future<void> setDailyReminderEnabled(bool enabled) async {
    _dailyReminderEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('daily_reminder_enabled', enabled);

    if (_notificationsEnabled) {
      if (enabled) {
        await _notificationService.scheduleDailyReminder(
          _currentLocale?.languageCode ?? 'es',
          _dailyReminderHour,
          _dailyReminderMinute,
        );
      } else {
        await _notificationService.cancelDailyReminder();
      }
    }
    notifyListeners();
  }

  Future<void> setDailyReminderTime(int hour, int minute) async {
    _dailyReminderHour = hour;
    _dailyReminderMinute = minute;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('daily_reminder_hour', hour);
    await prefs.setInt('daily_reminder_minute', minute);

    if (_notificationsEnabled && _dailyReminderEnabled) {
      await _notificationService.scheduleDailyReminder(
        _currentLocale?.languageCode ?? 'es',
        hour,
        minute,
      );
    }
    notifyListeners();
  }

  Future<void> setTipsEnabled(bool enabled) async {
    _tipsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tips_enabled', enabled);

    if (_notificationsEnabled) {
      if (enabled) {
        await _notificationService.scheduleMotivationalTips(
          _currentLocale?.languageCode ?? 'es',
        );
      } else {
        await _notificationService.cancelMotivationalTips();
      }
    }
    notifyListeners();
  }

  Future<void> setBudgetAlertsEnabled(bool enabled) async {
    _budgetAlertsEnabled = enabled;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('budget_alerts_enabled', enabled);

    if (!enabled) {
      // Retira las alertas ya publicadas para no dejar avisos obsoletos.
      await _notificationService.cancelBudgetAlerts(
        _categories.where((c) => c.monthlyBudget != null).map((c) => c.id),
      );
    }
    notifyListeners();
  }

  // --- Recurring Transactions ---
  Future<void> addRecurringTransaction(RecurringTransaction rt) async {
    _recurringTransactions.add(rt);
    await _recurringBox.put(rt.id, rt);
    _processRecurringTransactions();
    notifyListeners();
  }

  Future<void> updateRecurringTransaction(RecurringTransaction rt) async {
    final index = _recurringTransactions.indexWhere((r) => r.id == rt.id);
    if (index != -1) {
      _recurringTransactions[index] = rt;
      await _recurringBox.put(rt.id, rt);
      _processRecurringTransactions();
      notifyListeners();
    }
  }

  Future<void> deleteRecurringTransaction(String id) async {
    _recurringTransactions.removeWhere((r) => r.id == id);
    await _recurringBox.delete(id);
    notifyListeners();
  }

  // --- Notifications ---
  Future<void> markNotificationAsRead(String id) async {
    final notif = _notifications.firstWhere((n) => n.id == id);
    notif.isRead = true;
    await notif.save();
    notifyListeners();
  }

  Future<void> markAllNotificationsAsRead() async {
    for (var n in _notifications) {
      if (!n.isRead) {
        n.isRead = true;
        await n.save();
      }
    }
    notifyListeners();
  }

  Future<void> clearNotifications() async {
    _notifications.clear();
    await _notificationBox.clear();
    notifyListeners();
  }

  Future<void> addNotificationItem({
    required String title,
    required String body,
  }) async {
    final notif = NotificationItem(
      id: _uuid.v4(),
      title: title,
      body: body,
      date: DateTime.now(),
    );
    await _notificationBox.put(notif.id, notif);
    _notifications.insert(0, notif);
    notifyListeners();
  }
}
