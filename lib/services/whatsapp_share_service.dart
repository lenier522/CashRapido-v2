import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Envío de informes a WhatsApp.
///
/// Los resúmenes de texto se abren directamente en WhatsApp mediante el
/// esquema `whatsapp://send`. Si la aplicación no está instalada se usa el
/// enlace público `wa.me`, que abre WhatsApp Web o la tienda según la plataforma.
///
/// Los archivos (PDF/XLSX) no se pueden adjuntar de forma fiable desde un
/// enlace profundo, así que se entregan al selector nativo con WhatsApp como
/// destino sugerido en el texto.
abstract final class WhatsAppShareService {
  static const String _appSchemeUri = 'whatsapp://send';
  static const String _webHost = 'wa.me';

  /// Compone el mensaje final sin duplicar el encabezado cuando está vacío.
  static String composeMessage(String text, {String? caption}) {
    final String body = text.trim();
    final String heading = caption?.trim() ?? '';
    if (heading.isEmpty) return body;
    if (body.isEmpty || body == heading) return heading;
    return '$heading\n\n$body';
  }

  /// Abre WhatsApp con [text] ya escrito en el cuadro de mensaje.
  ///
  /// Devuelve `true` sólo cuando se pudo abrir WhatsApp (app o enlace web).
  static Future<bool> sendText(String text, {String? caption}) async {
    final String message = composeMessage(text, caption: caption);
    if (message.isEmpty) return false;

    if (!kIsWeb) {
      final Uri appUri = Uri.parse(
        '$_appSchemeUri?text=${Uri.encodeComponent(message)}',
      );
      if (await _canLaunch(appUri) && await _launch(appUri)) return true;
    }

    final Uri webUri = Uri.https(_webHost, '/', <String, String>{
      'text': message,
    });
    if (await _canLaunch(webUri)) return _launch(webUri);
    return false;
  }

  /// Genera el menú nativo para compartir uno o varios archivos.
  ///
  /// El texto incluye el encabezado para que WhatsApp aparezca como una opción
  /// clara, sin prometer que el archivo se haya enviado automáticamente.
  static Future<bool> shareFiles(List<String> paths, {String? text}) async {
    if (paths.isEmpty) return false;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: paths.map((String path) => XFile(path)).toList(),
          text: text,
        ),
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _canLaunch(Uri uri) async {
    try {
      return await canLaunchUrl(uri);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
