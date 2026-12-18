import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'backup_encryption_service.dart';
import 'receipt_storage_service.dart';

// Hardcoded list of database files to ensure we don't miss anything or include garbage
const List<String> _boxNames = <String>[
  // Core (Wallet)
  'transactions', 'categories', 'cards',
  // Business
  'businesses', 'products', 'sales', 'business_expenses', 'closings',
  // Recurring / notifications
  'recurring_transactions', 'notifications',
  // Business extras
  'product_categories', 'sellers', 'seller_inventory',
  // Loans (encrypted with a fixed key -> restores fine on any device)
  'loans', 'loan_payments', 'borrowers', 'loan_activities',
  // AI chat history
  'ai_chats',
  // Savings / net worth history
  'saving_goals', 'net_worth_snapshots',
];

/// Comprime y, si se pide, cifra la copia en un isolate de fondo.
///
/// Toda la CPU pesada (ZIP + PBKDF2 + AES) vive fuera del isolate principal
/// para que la interfaz siga respondiendo y el indicador de ocupado pueda
/// animarse.
Future<String> _createBackupInBackground(Map<String, Object?> args) async {
  final String appDirPath = args['appDirPath']! as String;
  final String outputDirPath = args['outputDirPath']! as String;
  final String receiptsFolder = args['receiptsFolder']! as String;
  final String zipPath = p.join(outputDirPath, 'cashrapido_backup.zip');

  final ZipFileEncoder encoder = ZipFileEncoder();
  try {
    encoder.create(zipPath);
    for (final String name in _boxNames) {
      final File file = File(p.join(appDirPath, '$name.hive'));
      if (file.existsSync()) {
        // Store JUST the filename, no folder paths
        await encoder.addFile(file, p.basename(file.path));
      }
    }

    // Las fotos de recibos viven fuera de Hive y se guardan en su carpeta.
    final Directory receiptsDir = Directory(p.join(appDirPath, receiptsFolder));
    if (await receiptsDir.exists()) {
      await for (final FileSystemEntity entity in receiptsDir.list()) {
        if (entity is! File) continue;
        await encoder.addFile(
          entity,
          '$receiptsFolder/${p.basename(entity.path)}',
        );
      }
    }
  } finally {
    encoder.close();
  }

  final File zipFile = File(zipPath);
  if (!zipFile.existsSync() || zipFile.lengthSync() == 0) {
    throw Exception('Error crítico: El archivo de respaldo se creó vacío.');
  }

  final String? password = args['password'] as String?;
  if (password == null || password.isEmpty) return zipPath;

  final String encryptedPath = args['encryptedPath']! as String;
  try {
    final List<int> encrypted = BackupEncryptionService.encryptBytes(
      await zipFile.readAsBytes(),
      password,
    );
    await File(encryptedPath).writeAsBytes(encrypted, flush: true);
    zipFile.deleteSync();
    return encryptedPath;
  } catch (_) {
    // Nunca dejar el Zip en claro si el cifrado falló.
    if (zipFile.existsSync()) zipFile.deleteSync();
    rethrow;
  }
}

/// Descifra, valida y restaura la copia en un isolate de fondo.
Future<int> _restoreBackupInBackground(Map<String, Object?> args) async {
  final String sourcePath = args['sourcePath']! as String;
  final String appDirPath = args['appDirPath']! as String;
  final String receiptsFolder = args['receiptsFolder']! as String;
  final String? password = args['password'] as String?;

  final File source = File(sourcePath);
  if (!source.existsSync()) {
    throw Exception('El archivo de respaldo no existe.');
  }

  List<int> bytes = await source.readAsBytes();
  if (bytes.isEmpty) throw Exception('El archivo de respaldo está vacío.');

  if (BackupEncryptionService.isEncrypted(bytes)) {
    if (password == null || password.isEmpty) {
      throw Exception(
        'Este respaldo está cifrado. Introduce la contraseña para restaurarlo.',
      );
    }
    try {
      bytes = BackupEncryptionService.decryptBytes(bytes, password);
    } on InvalidPasswordException {
      throw Exception(
        'Contraseña incorrecta o archivo de respaldo modificado.',
      );
    }
  }

  final Archive archive = ZipDecoder().decodeBytes(bytes);
  int restoredCount = 0;

  for (final ArchiveFile file in archive.files) {
    if (!file.isFile) continue;

    final String filename = p.basename(file.name);

    // SECURITY: Skip directory traversal attempts
    if (file.name.contains('..')) continue;

    // VALIDATION: Ignore .lock files explicitly
    if (filename.endsWith('.lock')) continue;

    final String normalizedName = file.name.replaceAll('\\', '/');
    if (normalizedName.startsWith('$receiptsFolder/')) {
      final bool isImage = filename.endsWith('.jpg') ||
          filename.endsWith('.jpeg') ||
          filename.endsWith('.png') ||
          filename.endsWith('.webp') ||
          filename.endsWith('.heic');
      if (!isImage) continue;

      final Directory receiptsDir = Directory(p.join(appDirPath, receiptsFolder));
      if (!await receiptsDir.exists()) {
        await receiptsDir.create(recursive: true);
      }
      final OutputFileStream output = OutputFileStream(
        p.join(receiptsDir.path, filename),
      );
      file.writeContent(output);
      await output.close();
      restoredCount++;
      continue;
    }

    if (filename.endsWith('.hive')) {
      final OutputFileStream output = OutputFileStream(
        p.join(appDirPath, filename),
      );
      file.writeContent(output);
      await output.close();
      restoredCount++;
    }
  }

  if (restoredCount == 0) {
    throw Exception(
      'No se encontraron archivos de datos válidos (.hive) en el respaldo.',
    );
  }
  return restoredCount;
}

class BackupService {
  /// Creates a validated Zip file containing the Hive databases.
  ///
  /// When [password] is provided, the Zip is encrypted with AES-256-GCM and
  /// the plain file is deleted. Returns the file that should be shared.
  Future<File> createBackup({String? password}) async {
    final Directory appDir = await getApplicationDocumentsDirectory();

    // Comprobación barata en el isolate principal antes de lanzar otro.
    final bool hasData = _boxNames.any(
      (String name) => File(p.join(appDir.path, '$name.hive')).existsSync(),
    );
    if (!hasData) {
      throw Exception(
        'Error: No existen datos para respaldar (Archivos .hive no encontrados).',
      );
    }

    Directory outputDir = appDir;
    if (Platform.isAndroid) {
      final Directory? extDir = await getExternalStorageDirectory();
      if (extDir != null) outputDir = extDir;
    }

    final String timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final String encryptedPath = password == null || password.isEmpty
        ? ''
        : p.join(
            outputDir.path,
            'cashrapido_backup_$timestamp.${BackupEncryptionService.fileExtension}',
          );

    final String resultPath = await compute(
      _createBackupInBackground,
      <String, Object?>{
        'appDirPath': appDir.path,
        'outputDirPath': outputDir.path,
        'receiptsFolder': ReceiptStorageService.folderName,
        'password': password,
        'encryptedPath': encryptedPath,
      },
    );

    final File result = File(resultPath);
    if (!result.existsSync() || result.lengthSync() == 0) {
      throw Exception('Error crítico: El archivo de respaldo se creó vacío.');
    }
    return result;
  }

  /// Restores data from a Zip or encrypted `.crbak` file.
  ///
  /// Encrypted backups require the password chosen by the user. Throws if the
  /// validation fails or the password is missing/wrong.
  Future<void> restoreBackup(File zipFile, {String? password}) async {
    final Directory appDir = await getApplicationDocumentsDirectory();
    await compute(
      _restoreBackupInBackground,
      <String, Object?>{
        'sourcePath': zipFile.path,
        'appDirPath': appDir.path,
        'receiptsFolder': ReceiptStorageService.folderName,
        'password': password,
      },
    );
  }
}
