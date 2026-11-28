import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Almacenamiento local de las fotos de recibos.
///
/// Lo usan los gastos del negocio y los movimientos personales. En el registro
/// sólo se guarda el nombre del archivo de la foto; la carpeta real se resuelve
/// en cada arranque porque en iOS la ruta de documentos cambia entre
/// instalaciones y actualizaciones.
abstract final class ReceiptStorageService {
  /// Carpeta dentro de los documentos de la app.
  static const String folderName = 'receipts';

  static const Uuid _uuid = Uuid();

  static String? _folderPath;
  static Future<void>? _initializing;

  /// Prepara la carpeta de recibos. Es idempotente y no lanza excepciones:
  /// si falla, la app sigue funcionando y se reintenta en el próximo guardado.
  static Future<void> initialize() {
    return _initializing ??= _doInitialize();
  }

  static Future<void> _doInitialize() async {
    try {
      final Directory documents = await getApplicationDocumentsDirectory();
      final Directory receipts = Directory(p.join(documents.path, folderName));
      if (!await receipts.exists()) {
        await receipts.create(recursive: true);
      }
      _folderPath = receipts.path;
    } catch (_) {
      _folderPath = null;
      // Permite reintentar cuando el sistema de archivos vuelva a responder.
      _initializing = null;
    }
  }

  /// `true` si [fileName] es un nombre plano y seguro (sin rutas ni `..`).
  ///
  /// Los nombres también llegan desde la nube, así que se validan antes de
  /// leer, escribir o borrar archivos locales.
  static bool isValidFileName(String? fileName) {
    if (fileName == null) return false;
    final String name = fileName.trim();
    if (name.isEmpty || name == '.' || name == '..') return false;
    if (name.contains('/') || name.contains('\\')) return false;
    return RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$').hasMatch(name);
  }

  /// Ruta absoluta de un recibo guardado, o `null` si aún no hay carpeta o el
  /// nombre no es seguro.
  static String? resolve(String? fileName) {
    if (!isValidFileName(fileName)) return null;
    final String? folder = _folderPath;
    if (folder == null) return null;
    return p.join(folder, fileName!.trim());
  }

  /// Escribe una imagen descargada de la nube con un nombre ya conocido.
  static Future<bool> saveBytes(String fileName, Uint8List bytes) async {
    if (!isValidFileName(fileName)) return false;
    if (_folderPath == null) {
      await initialize();
    }
    final String? folder = _folderPath;
    if (folder == null) return false;
    try {
      await Directory(folder).create(recursive: true);
      final File destination = File(p.join(folder, fileName.trim()));
      await destination.writeAsBytes(bytes, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Copia la imagen elegida a la carpeta de recibos y devuelve su nombre.
  ///
  /// Lanza [FileSystemException] si no se pudo preparar la carpeta o copiar la
  /// imagen; la pantalla que llama muestra el error al usuario.
  static Future<String> save(String sourcePath) async {
    if (_folderPath == null) {
      await initialize();
    }
    final String? folder = _folderPath;
    if (folder == null) {
      throw const FileSystemException(
        'No se pudo preparar la carpeta de recibos',
      );
    }
    await Directory(folder).create(recursive: true);

    final String fileName =
        'receipt_${_uuid.v4()}${_safeExtension(sourcePath)}';
    final File destination = File(p.join(folder, fileName));
    await File(sourcePath).copy(destination.path);
    return fileName;
  }

  /// Elimina un recibo. Un fallo de borrado nunca interrumpe la operación
  /// principal (por ejemplo, eliminar el gasto).
  static Future<void> delete(String? fileName) async {
    final String? path = resolve(fileName);
    if (path == null) return;
    try {
      final File file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // El archivo queda huérfano; no se rompe la app por ello.
    }
  }

  /// Extensiones que la app puede mostrar directamente con `Image.file`.
  static String _safeExtension(String path) {
    final String extension = p.extension(path).toLowerCase();
    switch (extension) {
      case '.jpg':
      case '.jpeg':
      case '.png':
      case '.webp':
      case '.heic':
        return extension == '.jpeg' ? '.jpg' : extension;
      default:
        return '.jpg';
    }
  }
}
