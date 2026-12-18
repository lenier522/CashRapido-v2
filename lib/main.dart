import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthState;

import 'screens/onboarding_screen.dart';
import 'screens/main_screen.dart';
import 'screens/licenses_screen.dart';
import 'models/models.dart';
import 'models/product.dart';
import 'models/product_category.dart';
import 'models/business.dart';
import 'models/sale.dart';
import 'models/seller.dart';
import 'models/seller_inventory.dart';
import 'models/business_expense.dart';
import 'models/closing.dart';
import 'models/recurring_transaction.dart';
import 'models/notification_item.dart';
import 'models/saving_goal.dart';
import 'models/net_worth_snapshot.dart';
import 'models/loan.dart';
import 'models/borrower.dart';
import 'models/loan_activity.dart';
import 'providers/app_provider.dart';

import 'dart:io' show Platform, Process;

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:intl/date_symbol_data_local.dart';

import 'services/app_info.dart';
import 'services/cloud_sync_service.dart';
import 'services/localization_service.dart';
import 'services/notification_service.dart';
import 'services/receipt_storage_service.dart';
import 'services/supabase_service.dart';
import 'services/trial_service.dart';
import 'screens/all_transactions_screen.dart';
import 'screens/savings_goals_screen.dart';

import 'providers/business_provider.dart';
import 'providers/loan_provider.dart';

import 'theme/app_theme.dart';

/// Navegador raíz. Permite abrir pantallas desde eventos globales (por
/// ejemplo, la acción "Ver gastos" de una alerta de presupuesto) sin depender
/// de un `BuildContext` concreto.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppInfo.initialize();
  await Hive.initFlutter();
  // Carpeta local donde se guardan las fotos de los recibos (negocio y
  // movimientos personales).
  await ReceiptStorageService.initialize();
  await initializeDateFormatting('es', null);
  // En release el archivo .env es un asset opcional: si falta, la app debe
  // arrancar igualmente con los valores por defecto de cada servicio.
  await dotenv.load(fileName: ".env", isOptional: true);

  // Conexión con Supabase. Si falla (sin red, servicio caído) la app sigue
  // arrancando y trabajando con los datos locales de Hive.
  await SupabaseService.initialize();

  // Register Adapters
  Hive.registerAdapter(CategoryAdapter());
  Hive.registerAdapter(InternalTransactionAdapter());
  Hive.registerAdapter(AccountCardAdapter());
  Hive.registerAdapter(ProductAdapter());

  // Business Module Adapters
  Hive.registerAdapter(BusinessAdapter());
  Hive.registerAdapter(SaleAdapter());
  Hive.registerAdapter(SaleItemAdapter());
  Hive.registerAdapter(BusinessExpenseAdapter());
  Hive.registerAdapter(ClosingAdapter());
  Hive.registerAdapter(ProductCategoryAdapter());
  Hive.registerAdapter(SellerAdapter());
  Hive.registerAdapter(SellerInventoryAdapter());

  // Loans Module Adapters
  Hive.registerAdapter(LoanAdapter());
  Hive.registerAdapter(LoanPaymentAdapter());
  Hive.registerAdapter(BorrowerAdapter());
  Hive.registerAdapter(InstallmentAdapter());
  Hive.registerAdapter(LoanActivityAdapter());

  // AI Chat Adapters
  Hive.registerAdapter(ChatMessageAdapter());
  Hive.registerAdapter(ChatConversationAdapter());

  // Recurring & Notifications
  Hive.registerAdapter(RecurringTransactionAdapter());
  Hive.registerAdapter(NotificationItemAdapter());

  // Metas de ahorro y patrimonio neto
  Hive.registerAdapter(SavingGoalAdapter());
  Hive.registerAdapter(NetWorthSnapshotAdapter());

  // Prueba gratuita de 7 días: al terminar no se borra nada. Se marca el
  // vencimiento para avisar y las cuentas adicionales quedan bloqueadas.
  final bool trialJustExpired = await TrialService.enforceAtStartup();

  // Open Boxes
  final Box<ChatConversation> chatBox = await Hive.openBox<ChatConversation>(
    'ai_chats',
  );
  CloudSyncService.registerBoxes(<String, Box<dynamic>>{'ai_chats': chatBox});

  final prefs = await SharedPreferences.getInstance();
  final bool seenOnboarding = prefs.getBool('seenOnboarding') ?? false;

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()..init()),
        ChangeNotifierProvider(create: (_) => BusinessProvider()..init()),
        ChangeNotifierProvider(
          create: (context) {
            final appProvider = Provider.of<AppProvider>(
              context,
              listen: false,
            );
            return LoanProvider()..init(appProvider: appProvider);
          },
        ),
      ],
      child: MyApp(
        seenOnboarding: seenOnboarding,
        trialJustExpired: trialJustExpired,
      ),
    ),
  );
}

class MyApp extends StatelessWidget {
  final bool seenOnboarding;

  /// `true` si la prueba gratuita acaba de terminar y las cuentas adicionales
  /// quedaron bloqueadas.
  final bool trialJustExpired;

  const MyApp({
    super.key,
    required this.seenOnboarding,
    this.trialJustExpired = false,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        // Ensure we wait for init to load locale, otherwise might flash default
        return MaterialApp(
          title: 'CashRapido',
          debugShowCheckedModeBanner: false,

          navigatorKey: appNavigatorKey,

          themeAnimationDuration: const Duration(milliseconds: 400),

          themeAnimationCurve: Curves.easeInOut,

          theme: AppTheme.light,

          darkTheme: AppTheme.dark,

          themeMode: provider.themeMode,

          locale: provider.currentLocale,

          supportedLocales: const [Locale('es'), Locale('en'), Locale('fr')],

          localizationsDelegates: [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],

          home: AuthWrapper(
            seenOnboarding: seenOnboarding,
            trialJustExpired: trialJustExpired,
          ),
        );
      },
    );
  }
}

class AuthWrapper extends StatefulWidget {
  final bool seenOnboarding;

  /// `true` si la prueba gratuita acaba de terminar y las cuentas adicionales
  /// quedaron bloqueadas.
  final bool trialJustExpired;

  const AuthWrapper({
    super.key,
    required this.seenOnboarding,
    this.trialJustExpired = false,
  });

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> with WidgetsBindingObserver {
  bool _isAuthenticated = false;
  bool _isLoading = true;
  String _authMethod = ''; // 'biometric', 'pin', 'password', or ''
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _activationCodeController =
      TextEditingController();

  /// Escucha el retorno del consentimiento de Google para entrar sin pedir
  /// ninguna otra acción al usuario.
  StreamSubscription<AuthState>? _authSubscription;

  // Hardware Lock State
  bool _isMacValid = true;
  bool _isDeviceAuthorized = true;
  bool _isCheckingMac = true;
  String? _hardwareLockError;

  // 1. MAC addresses authorized by the user for Windows clients
  final List<String> _allowedMacAddresses = [
    "6C-02-E0-C4-3B-C7".replaceAll(':', '-').toUpperCase(),
    "18-47-3D-86-5C-C9".replaceAll(':', '-').toUpperCase(),
    "18-47-3D-86-5C-CA".replaceAll(':', '-').toUpperCase(),
    "C8-9C-DC-31-B7-27".replaceAll(':', '-').toUpperCase(),
    // Add more MACs here...
  ];

  // 2. Predefined Activation Codes for manual unlocking
  final List<String> _validActivationCodes = [
    "CASH-W1ND-8XQ9",
    "RAPIDO-PC1-V2",
    "ADMIN-ROOT-X7",
    // Add more codes here...
  ];

  /// Evita que dos comprobaciones seguidas apliquen el bloqueo a la vez.
  bool _trialEnforcing = false;

  /// Evita repetir el aviso de fin de prueba en la misma sesión.
  bool _trialExpiryHandled = false;

  /// Comprueba el vencimiento aunque la app permanezca abierta más de 7 días.
  Timer? _trialTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _trialExpiryHandled = widget.trialJustExpired;
    _trialTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      final AppProvider app = context.read<AppProvider>();
      if (!app.isTrialExpiredWithoutPlan) {
        _trialExpiryHandled = false;
        return;
      }
      if (_trialExpiryHandled) return;
      _enforceTrialExpiry();
    });
    _listenToAuthChanges();
    _checkAuthentication();
    // Abre el historial filtrado cuando el usuario toca "Ver gastos" en una
    // alerta de presupuesto. Si aún no está autenticado, la categoría queda
    // pendiente y se abre al desbloquear la app.
    NotificationService.budgetAlertTap.addListener(
      _maybeOpenPendingBudgetAlert,
    );
    NotificationService.savingsGoalTap.addListener(
      _maybeOpenPendingSavingsGoal,
    );
    // Copia en la nube: escucha los cambios de los tres proveedores para
    // guardar el paquete del usuario unos segundos después de cada edición.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // La copia en la nube es de pago: el servicio consulta la licencia antes
      // de subir o recuperar, no solo la UI que lo muestra.
      CloudSyncService.bindLicenseCheck(
        () => context.read<AppProvider>().canSyncDrive,
      );
      CloudSyncService.attach(<Listenable>[
        context.read<AppProvider>(),
        context.read<BusinessProvider>(),
        context.read<LoanProvider>(),
      ]);
    });
    if (widget.trialJustExpired) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _showTrialEndedNotice();
      });
    }
  }

  /// Se suscribe al flujo de sesión de Supabase.
  ///
  /// La sesión se crea al conectar la cuenta de Google desde Perfil (Drive),
  /// así que aquí solo se refresca la pantalla y se guarda el perfil.
  Future<void> _listenToAuthChanges() async {
    if (!SupabaseService.isInitialized) {
      await SupabaseService.initialize();
    }
    if (!SupabaseService.isInitialized || !mounted) return;

    _authSubscription = SupabaseService.authStateChanges.listen((state) {
      if (!mounted) return;
      setState(() {});
      if (state.event == AuthChangeEvent.signedIn) {
        // Misma cuenta de Google para la app y para Drive.
        unawaited(context.read<AppProvider>().syncGoogleProfile());
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _enforceTrialExpiry();
    }
  }

  /// Si la prueba terminó mientras la app estaba en segundo plano, actualiza
  /// el estado y avisa al usuario. Los datos no se borran: solo se bloquean
  /// las cuentas adicionales.
  Future<void> _enforceTrialExpiry() async {
    if (!mounted || _trialEnforcing) return;

    final AppProvider app = Provider.of<AppProvider>(context, listen: false);
    final BusinessProvider business = Provider.of<BusinessProvider>(
      context,
      listen: false,
    );
    final LoanProvider loans = Provider.of<LoanProvider>(
      context,
      listen: false,
    );

    _trialEnforcing = true;
    try {
      // Si los providers aún están cargando, el arranque ya aplicó la prueba.
      if (app.isLoading || business.isLoading || loans.isLoading) return;
      if (!await TrialService.isExpiredWithoutPlan()) return;

      await app.refreshAccessState();
      _trialExpiryHandled = true;
      final bool justExpired = await TrialService.lockIfExpired();

      if (!mounted || !justExpired) return;
      await _showTrialEndedNotice();
    } finally {
      _trialEnforcing = false;
    }
  }

  Future<void> _showTrialEndedNotice() async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext ctx) => AlertDialog(
        icon: const Icon(Icons.lock_clock_rounded),
        title: Text(ctx.t('trial_ended_title')),
        content: Text(ctx.t('trial_ended_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(ctx.t('close')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LicensesScreen()),
              );
            },
            child: Text(ctx.t('upgrade_btn')),
          ),
        ],
      ),
    );
  }

  Future<void> _checkAuthentication() async {
    final provider = Provider.of<AppProvider>(context, listen: false);

    // CRITICAL: Wait for provider to finish loading from SharedPreferences
    while (provider.isLoading) {
      await Future.delayed(const Duration(milliseconds: 100));
    }

    // --- HARDWARE LOCK FOR WINDOWS ---
    if (!kIsWeb && Platform.isWindows) {
      bool macMatch = false;
      try {
        final result = await Process.run('getmac', []);
        final String output = result.stdout.toString().toUpperCase().replaceAll(
          ':',
          '-',
        );

        // 1. Check if any of the allowed MACs exist in the getmac output
        for (String allowedMac in _allowedMacAddresses) {
          if (output.contains(allowedMac)) {
            macMatch = true;
            break;
          }
        }
      } catch (e) {
        debugPrint("Error reading MAC address: \$e");
        _hardwareLockError = e.toString();
      }

      // If MAC is not valid, hard block.
      if (!macMatch) {
        if (mounted) {
          setState(() {
            _isMacValid = false;
            _isCheckingMac = false;
            _isLoading = false;
          });
        }
        return;
      }

      // If MAC is valid, check if they have provided an activation code yet
      final prefs = await SharedPreferences.getInstance();
      final bool isManuallyActivated =
          prefs.getBool('windows_activated') ?? false;

      if (!isManuallyActivated) {
        if (mounted) {
          setState(() {
            _isDeviceAuthorized = false;
            _isCheckingMac = false;
            _isLoading = false;
          });
        }
        return; // Wait for activation code
      }
    }

    if (mounted) {
      setState(() {
        _isCheckingMac = false;
      });
    }
    // ---------------------------------

    // Check what auth methods are enabled
    final bool biometricsEnabled = provider.biometricsEnabled;
    final bool hasPinSet = provider.hasPinSet;
    final bool hasPasswordSet = provider.hasPasswordSet;

    // If nothing is set, allow access
    if (!biometricsEnabled && !hasPinSet && !hasPasswordSet) {
      if (mounted) {
        setState(() {
          _isAuthenticated = true;
          _isLoading = false;
        });
      }
      return;
    }

    // Priority: Biometrics > PIN > Password
    if (biometricsEnabled && (!Platform.isWindows || kIsWeb)) {
      bool authenticated = false;
      try {
        authenticated = await provider.authenticate();
      } catch (e) {
        // Biometric failed, fallback to PIN/Password
      }

      if (authenticated) {
        if (mounted) {
          setState(() {
            _isAuthenticated = true;
            _isLoading = false;
          });
        }
        return;
      }
    }

    // Show PIN or Password entry
    if (mounted) {
      setState(() {
        if (hasPinSet) {
          _authMethod = 'pin';
        } else if (hasPasswordSet) {
          _authMethod = 'password';
        }
        _isLoading = false;
      });
    }
  }

  void _validatePin() {
    final provider = Provider.of<AppProvider>(context, listen: false);
    if (provider.validatePin(_pinController.text)) {
      setState(() => _isAuthenticated = true);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('PIN incorrecto')));
      _pinController.clear();
    }
  }

  void _validatePassword() {
    final provider = Provider.of<AppProvider>(context, listen: false);
    if (provider.validatePassword(_passwordController.text)) {
      setState(() => _isAuthenticated = true);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Contraseña incorrecta')));
      _passwordController.clear();
    }
  }

  Future<void> _validateActivationCode() async {
    final code = _activationCodeController.text.trim().toUpperCase();
    if (_validActivationCodes.contains(code)) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('windows_activated', true);

      // Successfully activated, resume normal startup
      setState(() {
        _isDeviceAuthorized = true;
        // Resume _checkAuthentication to handle PIN/Passwords normally
        _checkAuthentication();
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('¡Equipo Activado Exitosamente!')),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Código de activación inválido')),
      );
      _activationCodeController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _isCheckingMac) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!_isMacValid) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.block, size: 80, color: Colors.redAccent),
                const SizedBox(height: 24),
                Text(
                  "Equipo No Autorizado",
                  style: GoogleFonts.outfit(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.redAccent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Esta aplicación no está autorizada para ejecutarse en este equipo. La dirección física (MAC) no está registrada.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                ),
                if (_hardwareLockError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text(
                      "Error de Diagnóstico: \$_hardwareLockError",
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_isDeviceAuthorized) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.vpn_key, size: 80, color: Colors.blueAccent),
                const SizedBox(height: 24),
                Text(
                  "Activación Requerida",
                  style: GoogleFonts.outfit(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueAccent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  "Este equipo está registrado pero requiere un código de activación inicial para comenzar a usar CashRapido.",
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 16,
                    color: Theme.of(context).textTheme.bodyMedium?.color,
                  ),
                ),
                const SizedBox(height: 48),
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _activationCodeController,
                    decoration: const InputDecoration(
                      labelText: 'Código de Activación',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.key),
                    ),
                    onSubmitted: (_) => _validateActivationCode(),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _validateActivationCode,
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text("Activar Equipo"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_isAuthenticated) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.lock, size: 80, color: Colors.deepPurple),
                const SizedBox(height: 24),
                Text(
                  "CashRapido Bloqueado",
                  style: GoogleFonts.outfit(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 32),

                // PIN Entry
                if (_authMethod == 'pin') ...[
                  TextField(
                    controller: _pinController,
                    decoration: const InputDecoration(
                      labelText: 'Ingresa tu PIN',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.pin),
                    ),
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 6,
                    onSubmitted: (_) => _validatePin(),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _validatePin,
                    icon: const Icon(Icons.lock_open),
                    label: const Text("Desbloquear"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                  ),
                ],

                // Password Entry
                if (_authMethod == 'password') ...[
                  TextField(
                    controller: _passwordController,
                    decoration: const InputDecoration(
                      labelText: 'Ingresa tu Contraseña',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.password),
                    ),
                    obscureText: true,
                    onSubmitted: (_) => _validatePassword(),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: _validatePassword,
                    icon: const Icon(Icons.lock_open),
                    label: const Text("Desbloquear"),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                  ),
                ],

                // Biometric retry button
                if (Provider.of<AppProvider>(
                  context,
                  listen: false,
                ).biometricsEnabled) ...[
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: _checkAuthentication,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text("Usar Biometría"),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeOpenPendingBudgetAlert();
      _maybeOpenPendingSavingsGoal();
    });
    return widget.seenOnboarding
        ? const MainScreen()
        : const OnboardingScreen();
  }

  /// Si hay una alerta de presupuesto pendiente y la app ya está desbloqueada,
  /// abre el historial filtrado por esa categoría.
  void _maybeOpenPendingBudgetAlert() {
    final String? categoryId = NotificationService.budgetAlertTap.value;
    if (categoryId == null) return;
    if (!_isAuthenticated || !widget.seenOnboarding) return;

    final NavigatorState? navigator = appNavigatorKey.currentState;
    if (navigator == null) return;

    NotificationService.budgetAlertTap.value = null;
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => AllTransactionsScreen(initialCategoryId: categoryId),
      ),
    );
  }

  void _maybeOpenPendingSavingsGoal() {
    final String? goalId = NotificationService.savingsGoalTap.value;
    if (goalId == null) return;
    if (!_isAuthenticated || !widget.seenOnboarding) return;
    final NavigatorState? navigator = appNavigatorKey.currentState;
    if (navigator == null) return;
    NotificationService.savingsGoalTap.value = null;
    navigator.push(
      MaterialPageRoute<void>(builder: (_) => const SavingsGoalsScreen()),
    );
  }

  @override
  void dispose() {
    _trialTimer?.cancel();
    _authSubscription?.cancel();
    NotificationService.budgetAlertTap.removeListener(
      _maybeOpenPendingBudgetAlert,
    );
    NotificationService.savingsGoalTap.removeListener(
      _maybeOpenPendingSavingsGoal,
    );
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    _passwordController.dispose();
    _activationCodeController.dispose();
    super.dispose();
  }
}
