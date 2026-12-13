import 'package:material_ui/material_ui.dart';

import '../services/localization_service.dart';
import '../services/report_email_service.dart';
import '../widgets/design/cash_snack.dart';

/// Entrega [filePath] al cliente de correo del usuario y muestra el resultado.
///
/// Centraliza el flujo para que todas las pantallas de exportación (estadísticas,
/// cuenta, cierres y préstamos) se comporten igual: primero `mailto:` y, si no
/// hay cliente de correo, el selector nativo con el archivo adjunto.
///
/// Cuando [filePath] es `null` se envía sólo el resumen de texto ([body]).
/// Los mensajes al usuario se localizan con las claves `email_*`.
Future<void> sendReportByEmail(
  BuildContext context, {
  String? filePath,
  String? subject,
  String? body,
}) async {
  final ReportEmailResult result = await ReportEmailService.send(
    filePath: filePath,
    subject: subject ?? context.t('email_report_subject'),
    body: body ?? context.t('email_report_body'),
  );

  if (!context.mounted) return;

  switch (result) {
    case ReportEmailResult.emailOpened:
      CashSnack.success(context, context.t('email_opened'));
    case ReportEmailResult.shared:
      CashSnack.success(context, context.t('email_fallback_shared'));
    case ReportEmailResult.failed:
      CashSnack.error(context, context.t('email_not_available'));
  }
}
