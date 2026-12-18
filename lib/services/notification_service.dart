import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'dart:math';

import 'localization_service.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  /// Categoría pendiente de abrir cuando el usuario toca la acción
  /// "Ver gastos" de una alerta de presupuesto.
  ///
  /// Se expone como [ValueNotifier] porque el toque puede ocurrir antes de que
  /// la pantalla principal esté montada (arranque en frío) o mientras la app
  /// está bloqueada. La pantalla principal la consume una vez autenticada.
  static final ValueNotifier<String?> budgetAlertTap = ValueNotifier<String?>(
    null,
  );

  /// Meta pendiente de abrir cuando el usuario toca un aviso de meta de ahorro.
  static final ValueNotifier<String?> savingsGoalTap = ValueNotifier<String?>(
    null,
  );

  Future<void> initialize() async {
    if (_initialized) return;

    // Initialize timezone
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('America/Havana')); // Cuba timezone

    // Android initialization settings
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const initSettings = InitializationSettings(android: androidSettings);

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // Si la app se abrió desde una notificación (arranque en frío), el toque
    // no llega por el callback sino por los detalles de lanzamiento.
    try {
      final launchDetails = await _notifications
          .getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp ?? false) {
        final response = launchDetails!.notificationResponse;
        if (response != null) _onNotificationTap(response);
      }
    } catch (_) {
      // En plataformas sin soporte de lanzamiento simplemente se ignora.
    }

    _initialized = true;
  }

  void _onNotificationTap(NotificationResponse response) {
    final String? payload = response.payload;
    debugPrint('Notification tapped: $payload');
    if (payload != null && payload.startsWith('budget:')) {
      budgetAlertTap.value = payload.substring('budget:'.length);
    } else if (payload != null && payload.startsWith('savings_goal:')) {
      savingsGoalTap.value = payload.substring('savings_goal:'.length);
    }
  }

  // Request notification permissions (Android 13+)
  Future<bool> requestPermissions() async {
    // Sin plugin inicializado (escritorio) no hay permiso que solicitar y
    // `resolvePlatformSpecificImplementation` lanzaría LateInitializationError.
    if (!_initialized) return false;

    try {
      final android = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        return granted ?? false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Estado real del permiso/ajuste de notificaciones del sistema.
  ///
  /// Devuelve `true` si el sistema permite publicar notificaciones,
  /// `false` si están bloqueadas y `null` si no se puede determinar
  /// (por ejemplo, servicio no inicializado o plataforma no Android).
  /// No solicita permisos: solo consulta.
  Future<bool?> areNotificationsEnabled() async {
    if (!_initialized) return null;

    try {
      final android = _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      if (android == null) return true;

      try {
        return await android.areNotificationsEnabled();
      } catch (_) {
        return null;
      }
    } catch (_) {
      return null;
    }
  }

  // Schedule all notifications
  Future<void> scheduleAllNotifications(
    String langCode, {
    bool dailyReminderEnabled = true,
    int dailyReminderHour = 9,
    int dailyReminderMinute = 0,
    bool tipsEnabled = true,
  }) async {
    if (!_initialized) return;
    if (dailyReminderEnabled) {
      await scheduleDailyReminder(
        langCode,
        dailyReminderHour,
        dailyReminderMinute,
      );
    } else {
      await cancelDailyReminder();
    }
    await scheduleWeeklySummary(langCode);
    if (tipsEnabled) {
      await scheduleMotivationalTips(langCode);
    } else {
      await cancelMotivationalTips();
    }
  }

  Future<void> cancelDailyReminder() async {
    if (!_initialized) return;
    await _notifications.cancel(0);
  }

  Future<void> cancelMotivationalTips() async {
    if (!_initialized) return;
    await _notifications.cancel(10);
    await _notifications.cancel(11);
    await _notifications.cancel(12);
  }

  // Daily reminder at custom time
  Future<void> scheduleDailyReminder(
    String langCode,
    int hour,
    int minute,
  ) async {
    if (!_initialized) return;
    final title = AppLocalizations.getString(langCode, 'notif_daily_title');
    final body = AppLocalizations.getString(langCode, 'notif_daily_body');

    await _notifications.zonedSchedule(
      0, // Notification ID
      title,
      body,
      _nextInstanceOfTime(hour, minute),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reminder',
          'Recordatorios Diarios',
          channelDescription: 'Recordatorios diarios para registrar gastos',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  // Weekly summary on Sundays at 7:00 PM
  Future<void> scheduleWeeklySummary(String langCode) async {
    if (!_initialized) return;
    final title = AppLocalizations.getString(langCode, 'notif_weekly_title');
    final body = AppLocalizations.getString(langCode, 'notif_weekly_body');

    await _notifications.zonedSchedule(
      1, // Notification ID
      title,
      body,
      _nextInstanceOfWeekday(DateTime.sunday, 19, 0),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'weekly_summary',
          'Resumen Semanal',
          channelDescription: 'Resumen semanal de gastos',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  // Motivational tips (3 random times per week)
  Future<void> scheduleMotivationalTips(String langCode) async {
    if (!_initialized) return;
    // Schedule 3 tips per week (Mon, Wed, Fri at different times)
    final schedules = [
      {'day': DateTime.monday, 'hour': 14, 'minute': 0},
      {'day': DateTime.wednesday, 'hour': 16, 'minute': 30},
      {'day': DateTime.friday, 'hour': 12, 'minute': 0},
    ];

    final title = AppLocalizations.getString(langCode, 'notif_tip_title');

    for (int i = 0; i < schedules.length; i++) {
      final schedule = schedules[i];
      // Pick a random tip key from tip_1 to tip_5
      final randomTipKey = 'tip_${Random().nextInt(5) + 1}';
      final randomTip = AppLocalizations.getString(langCode, randomTipKey);

      await _notifications.zonedSchedule(
        10 + i, // Notification IDs: 10, 11, 12
        title,
        randomTip,
        _nextInstanceOfWeekday(
          schedule['day'] as int,
          schedule['hour'] as int,
          schedule['minute'] as int,
        ),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'financial_tips',
            'Tips Financieros',
            channelDescription: 'Consejos y motivación financiera',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            icon: '@mipmap/ic_launcher',
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    }
  }

  // Cancel all scheduled notifications
  Future<void> cancelAllNotifications() async {
    if (!_initialized) return;
    await _notifications.cancelAll();
  }

  // Helper: Get next instance of specific time today/tomorrow
  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    return scheduledDate;
  }

  // Helper: Get next instance of specific weekday and time
  tz.TZDateTime _nextInstanceOfWeekday(int weekday, int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    while (scheduledDate.weekday != weekday || scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    return scheduledDate;
  }

  // Schedule notification for loan installment due date
  Future<void> scheduleInstallmentReminder({
    required String langCode,
    required String loanId,
    required int installmentNumber,
    required String borrowerName,
    required double amount,
    required String currency,
    required DateTime dueDate,
  }) async {
    if (!_initialized) return;
    // Generate a unique positive 32-bit int notification ID
    final notificationId = (loanId.hashCode + installmentNumber) & 0x7FFFFFFF;

    final title = langCode == 'es' ? 'Vencimiento de Cuota' : 'Installment Due';
    final body = langCode == 'es'
        ? 'La cuota #$installmentNumber de $borrowerName por \$${amount.toStringAsFixed(2)} $currency vence hoy.'
        : 'Installment #$installmentNumber for $borrowerName of \$${amount.toStringAsFixed(2)} $currency is due today.';

    // Schedule for 9:00 AM on the due date in Cuba/Local time
    final scheduledDate = tz.TZDateTime(
      tz.local,
      dueDate.year,
      dueDate.month,
      dueDate.day,
      9, // Hour
      0, // Minute
    );

    // If scheduled time is in the past, don't schedule it
    if (scheduledDate.isBefore(tz.TZDateTime.now(tz.local))) return;

    await _notifications.zonedSchedule(
      notificationId,
      title,
      body,
      scheduledDate,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'loan_reminders',
          'Recordatorios de Préstamos',
          channelDescription: 'Notificaciones sobre cuotas por cobrar hoy',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancelInstallmentReminder(
    String loanId,
    int installmentNumber,
  ) async {
    if (!_initialized) return;
    final notificationId = (loanId.hashCode + installmentNumber) & 0x7FFFFFFF;
    await _notifications.cancel(notificationId);
  }

  /// Identificador estable y positivo para la alerta de una categoría.
  ///
  /// Se reserva el bit alto para no chocar con los identificadores fijos de
  /// recordatorios (0, 1, 10-12) ni con los de préstamos. Se usa un hash propio
  /// (FNV-1a) en lugar de `String.hashCode` para que el id no cambie entre
  /// ejecuciones: de lo contrario una alerta publicada antes de reiniciar la
  /// app no podría cancelarse después.
  int _budgetNotificationId(String categoryId) =>
      0x40000000 | (_stableHash(categoryId) & 0x0FFFFFFF);

  int _stableHash(String value) {
    int hash = 0x811C9DC5;
    for (final int codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }

  /// Publica de inmediato una alerta de presupuesto para [categoryId].
  ///
  /// El mensaje se localiza con las claves `notif_budget_*`. La notificación
  /// incluye la acción "Ver gastos" y un payload `budget:<categoryId>` que la
  /// pantalla principal usa para abrir el historial filtrado por categoría.
  Future<void> showBudgetAlert({
    required String langCode,
    required String categoryId,
    required String categoryName,
    required double spent,
    required double budget,
    required bool exceeded,
  }) async {
    if (!_initialized) return;

    final String title = AppLocalizations.getString(
      langCode,
      exceeded ? 'notif_budget_exceeded_title' : 'notif_budget_warning_title',
    );
    final String template = AppLocalizations.getString(
      langCode,
      exceeded ? 'notif_budget_exceeded_body' : 'notif_budget_warning_body',
    );
    final String body = template
        .replaceAll('{category}', categoryName)
        .replaceAll('{spent}', spent.toStringAsFixed(2))
        .replaceAll('{budget}', budget.toStringAsFixed(2));
    final String actionLabel = AppLocalizations.getString(
      langCode,
      'notif_budget_view',
    );

    await _notifications.show(
      _budgetNotificationId(categoryId),
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'budget_alerts',
          'Alertas de Presupuesto',
          channelDescription:
              'Avisos cuando una categoría supera su presupuesto mensual',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          actions: <AndroidNotificationAction>[
            AndroidNotificationAction(
              'view_expenses',
              actionLabel,
              showsUserInterface: true,
            ),
          ],
        ),
      ),
      payload: 'budget:$categoryId',
    );
  }

  int _savingsGoalNotificationId(String goalId) =>
      0x50000000 | (_stableHash(goalId) & 0x0FFFFFFF);

  Future<void> showSavingsGoalMilestone({
    required String langCode,
    required String goalId,
    required String goalName,
    required int percent,
    required double saved,
    required double target,
    required String currencySymbol,
    required int level,
  }) async {
    if (!_initialized) return;
    final String title = AppLocalizations.getString(
      langCode,
      'notif_savings_goal_title',
    );
    final String key = switch (level) {
      100 => 'notif_savings_goal_100',
      75 => 'notif_savings_goal_75',
      _ => 'notif_savings_goal_50',
    };
    final String body = AppLocalizations.getString(langCode, key)
        .replaceAll('{name}', goalName)
        .replaceAll('{percent}', '$percent')
        .replaceAll('{saved}', '$currencySymbol${saved.toStringAsFixed(2)}')
        .replaceAll('{target}', '$currencySymbol${target.toStringAsFixed(2)}');

    await _notifications.show(
      _savingsGoalNotificationId(goalId),
      title,
      body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'savings_goal_alerts',
          'Metas de ahorro',
          channelDescription:
              'Avisos cuando una meta de ahorro alcanza 50%, 75% o 100%',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: 'savings_goal:$goalId',
    );
  }

  /// Cancela las alertas de presupuesto de las categorías indicadas.
  Future<void> cancelBudgetAlerts(Iterable<String> categoryIds) async {
    if (!_initialized) return;
    for (final String categoryId in categoryIds) {
      await _notifications.cancel(_budgetNotificationId(categoryId));
    }
  }
}
