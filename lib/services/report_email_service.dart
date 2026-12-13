import 'package:share_plus/share_plus.dart';

import 'official_links.dart';

/// Resultado de intentar entregar un informe al cliente de correo.
enum ReportEmailResult {
  /// Se abrió el compositor de correo con el asunto y el cuerpo preparados.
  emailOpened,

  /// No se pudo abrir el correo, pero el informe se entregó al selector
  /// nativo para que el usuario elija una aplicación (correo incluido).
  shared,

  /// Ni el correo ni el selector pudieron abrirse.
  failed,
}

/// Envío de informes generados por la app al correo del usuario.
///
/// Los enlaces `mailto:` no admiten adjuntos, por lo que el flujo es:
///
/// 1. Abrir el compositor de correo con asunto y cuerpo ya escritos.
/// 2. Si el dispositivo no tiene cliente de correo, entregar el archivo al
///    selector nativo con [SharePlus] (desde allí se puede elegir la app de
///    correo y adjuntar el informe).
///
/// Nunca afirma que el correo se haya enviado: sólo que la app de correo o el
/// selector se abrieron.
abstract final class ReportEmailService {
  static Future<ReportEmailResult> send({
    String? filePath,
    required String subject,
    required String body,
  }) async {
    final bool opened = await LinkLauncher.email(
      // Sin destinatario: el usuario decide a quién envía el informe.
      to: '',
      subject: subject,
      body: body,
    );
    if (opened) return ReportEmailResult.emailOpened;

    try {
      await SharePlus.instance.share(
        ShareParams(
          subject: subject,
          text: body,
          files: filePath == null ? null : <XFile>[XFile(filePath)],
        ),
      );
      return ReportEmailResult.shared;
    } catch (_) {
      return ReportEmailResult.failed;
    }
  }
}
