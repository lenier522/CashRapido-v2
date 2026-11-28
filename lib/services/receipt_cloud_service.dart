import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'receipt_storage_service.dart';
import 'supabase_service.dart';

/// Copia las fotos de los recibos a Supabase Storage.
///
/// Cada usuario guarda sus imágenes bajo `<uid>/<archivo>` y las políticas RLS
/// del bucket impiden leer las de otra cuenta. En los datos solo viaja el
/// nombre del archivo; los bytes se suben y bajan desde Storage.
///
/// La sincronización es tolerante a fallos: si una imagen no se puede subir o
/// bajar, el resto de los datos sigue sincronizándose y se reintenta en la
/// próxima pasada.
abstract final class ReceiptCloudService {
  /// Bucket privado creado por la migración de Supabase.
  static const String bucket = 'receipts';

  static const String _uploadedPrefix = 'receipt_cloud_uploaded_';
  static const String _pendingDeletesPrefix = 'receipt_cloud_pending_deletes_';

  static bool get isAvailable =>
      SupabaseService.isInitialized && SupabaseService.isSignedIn;

  static String? get _userId => SupabaseService.currentUser?.id;

  /// Sube las imágenes referenciadas que aún no estén en la nube.
  static Future<void> syncUp(Iterable<String?> fileNames) async {
    final String? uid = _userId;
    if (!isAvailable || uid == null) return;

    try {
      await ReceiptStorageService.initialize();
      await _processPendingDeletes(uid);

      final List<String> names = _cleanNames(fileNames);
      if (names.isEmpty) return;

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Set<String> uploaded = _readSet(prefs, _uploadedKey(uid));
      bool changed = false;

      for (final String name in names) {
        if (uploaded.contains(name)) continue;

        final String? path = ReceiptStorageService.resolve(name);
        if (path == null) continue;

        try {
          final File file = File(path);
          if (!await file.exists()) continue;
          final Uint8List bytes = await file.readAsBytes();
          if (bytes.isEmpty) continue;

          await SupabaseService.client.storage
              .from(bucket)
              .uploadBinary(
                _remotePath(uid, name),
                bytes,
                fileOptions: FileOptions(
                  upsert: true,
                  contentType: _contentType(name),
                ),
              );
          uploaded.add(name);
          changed = true;
        } catch (e) {
          debugPrint('No se pudo subir el recibo $name: $e');
        }
      }

      if (changed) {
        await _writeSet(prefs, _uploadedKey(uid), uploaded);
      }
    } catch (e) {
      debugPrint('No se pudieron sincronizar los recibos: $e');
    }
  }

  /// Descarga desde la nube las imágenes que falten en este dispositivo.
  static Future<void> downloadMissing(Iterable<String?> fileNames) async {
    final String? uid = _userId;
    if (!isAvailable || uid == null) return;

    try {
      await ReceiptStorageService.initialize();

      final List<String> names = _cleanNames(fileNames);
      if (names.isEmpty) return;

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Set<String> uploaded = _readSet(prefs, _uploadedKey(uid));
      bool changed = false;

      for (final String name in names) {
        final String? path = ReceiptStorageService.resolve(name);
        if (path == null) continue;

        try {
          final File local = File(path);
          if (await local.exists() && await local.length() > 0) {
            // Ya estaba en el dispositivo. No se marca como subida: si aún no
            // está en Storage, el próximo push la subirá.
            continue;
          }

          final Uint8List bytes = await SupabaseService.client.storage
              .from(bucket)
              .download(_remotePath(uid, name));
          if (await ReceiptStorageService.saveBytes(name, bytes)) {
            uploaded.add(name);
            changed = true;
          }
        } catch (e) {
          debugPrint('No se pudo descargar el recibo $name: $e');
        }
      }

      if (changed) {
        await _writeSet(prefs, _uploadedKey(uid), uploaded);
      }
    } catch (e) {
      debugPrint('No se pudieron descargar los recibos: $e');
    }
  }

  /// Elimina un recibo en local y, si hay sesión, también en la nube.
  ///
  /// Si la red falla, la eliminación remota queda en una cola que se reintenta
  /// en la próxima sincronización. El archivo local se borra siempre.
  static Future<void> deleteReceipt(String? fileName) async {
    final String? name = _validName(fileName);
    await ReceiptStorageService.delete(name);
    if (name == null) return;

    final String? uid = _userId;
    if (!isAvailable || uid == null) return;

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Set<String> pending = _readSet(prefs, _pendingKey(uid));

      if (await _removeRemote(uid, <String>{name})) {
        pending.remove(name);
        final Set<String> uploaded = _readSet(prefs, _uploadedKey(uid))
          ..remove(name);
        await _writeSet(prefs, _pendingKey(uid), pending);
        await _writeSet(prefs, _uploadedKey(uid), uploaded);
      } else {
        pending.add(name);
        await _writeSet(prefs, _pendingKey(uid), pending);
      }
    } catch (e) {
      debugPrint('No se pudo programar el borrado remoto del recibo: $e');
    }
  }

  /// Variante para restablecimientos: borra varios recibos locales y hace una
  /// sola llamada a Storage.
  static Future<void> deleteReceipts(Iterable<String?> fileNames) async {
    final List<String> names = _cleanNames(fileNames);
    for (final String name in names) {
      await ReceiptStorageService.delete(name);
    }
    if (names.isEmpty) return;

    final String? uid = _userId;
    if (!isAvailable || uid == null) return;

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Set<String> pending = _readSet(prefs, _pendingKey(uid));

      if (await _removeRemote(uid, names.toSet())) {
        pending.removeAll(names);
        final Set<String> uploaded = _readSet(prefs, _uploadedKey(uid))
          ..removeAll(names);
        await _writeSet(prefs, _pendingKey(uid), pending);
        await _writeSet(prefs, _uploadedKey(uid), uploaded);
      } else {
        pending.addAll(names);
        await _writeSet(prefs, _pendingKey(uid), pending);
      }
    } catch (e) {
      debugPrint('No se pudo programar el borrado remoto de los recibos: $e');
    }
  }

  static Future<void> _processPendingDeletes(String uid) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final Set<String> pending = _readSet(prefs, _pendingKey(uid));
    if (pending.isEmpty) return;

    if (!await _removeRemote(uid, pending)) return;

    final Set<String> uploaded = _readSet(prefs, _uploadedKey(uid))
      ..removeAll(pending);
    await _writeSet(prefs, _pendingKey(uid), <String>{});
    await _writeSet(prefs, _uploadedKey(uid), uploaded);
  }

  static Future<bool> _removeRemote(String uid, Set<String> names) async {
    if (names.isEmpty) return true;
    try {
      await SupabaseService.client.storage
          .from(bucket)
          .remove(names.map((String name) => _remotePath(uid, name)).toList());
      return true;
    } catch (e) {
      debugPrint('No se pudieron eliminar recibos de Storage: $e');
      return false;
    }
  }

  static String _remotePath(String uid, String fileName) => '$uid/$fileName';

  static List<String> _cleanNames(Iterable<String?> fileNames) {
    final Set<String> names = <String>{};
    for (final String? fileName in fileNames) {
      final String? name = _validName(fileName);
      if (name != null) names.add(name);
    }
    return names.toList(growable: false);
  }

  static String? _validName(String? fileName) {
    final String? name = fileName?.trim();
    return ReceiptStorageService.isValidFileName(name) ? name : null;
  }

  static String _contentType(String fileName) {
    switch (p.extension(fileName).toLowerCase()) {
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.heic':
        return 'image/heic';
      default:
        return 'image/jpeg';
    }
  }

  static String _uploadedKey(String uid) => '$_uploadedPrefix$uid';

  static String _pendingKey(String uid) => '$_pendingDeletesPrefix$uid';

  static Set<String> _readSet(SharedPreferences prefs, String key) {
    return (prefs.getStringList(key) ?? const <String>[]).toSet();
  }

  static Future<void> _writeSet(
    SharedPreferences prefs,
    String key,
    Set<String> values,
  ) async {
    final List<String> list = values.toList(growable: false)..sort();
    await prefs.setStringList(key, list);
  }
}
