import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cashrapido/services/backup_encryption_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Iteraciones reducidas sólo en pruebas: el formato guarda el valor y la
  // aplicación usa 210000.
  const int testIterations = 10000;

  Uint8List encrypt(String plain, String password) =>
      BackupEncryptionService.encryptBytes(
        utf8.encode(plain),
        password,
        iterations: testIterations,
      );

  group('BackupEncryptionService', () {
    test('detecta la cabecera cifrada por contenido', () {
      final Uint8List encrypted = encrypt('datos', 'password123');
      expect(BackupEncryptionService.isEncrypted(encrypted), isTrue);
      expect(
        BackupEncryptionService.isEncrypted(utf8.encode('PK zip')),
        isFalse,
      );
    });

    test('descifra exactamente el contenido original', () {
      final String original = 'transacciones|ventas|recibos\n' * 20;
      final Uint8List encrypted = encrypt(original, 'claveSegura123');
      final Uint8List decrypted = BackupEncryptionService.decryptBytes(
        encrypted,
        'claveSegura123',
      );
      expect(utf8.decode(decrypted), original);
    });

    test('rechaza una contraseña incorrecta', () {
      final Uint8List encrypted = encrypt('información', 'claveCorrecta1');
      expect(
        () => BackupEncryptionService.decryptBytes(encrypted, 'claveMala123'),
        throwsA(isA<InvalidPasswordException>()),
      );
    });

    test('rechaza un archivo modificado', () {
      final Uint8List encrypted = encrypt('información', 'claveCorrecta1');
      encrypted[encrypted.length - 1] ^= 0xFF;
      expect(
        () => BackupEncryptionService.decryptBytes(encrypted, 'claveCorrecta1'),
        throwsA(isA<InvalidPasswordException>()),
      );
    });

    test('exige al menos 8 caracteres', () {
      expect(() => encrypt('datos', 'corta'), throwsA(isA<FormatException>()));
    });

    test('cifra y descifra archivos usando isolate de fondo', () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'cashrapido_backup_test',
      );
      addTearDown(() => dir.delete(recursive: true));

      final File plain = File('${dir.path}/plain.zip');
      await plain.writeAsBytes(utf8.encode('contenido del respaldo'));
      final String encryptedPath = '${dir.path}/backup.crbak';

      final File encrypted = await BackupEncryptionService.encryptFile(
        plain,
        'claveSegura1',
        encryptedPath,
        iterations: testIterations,
      );
      expect(
        BackupEncryptionService.isEncrypted(await encrypted.readAsBytes()),
        isTrue,
      );

      final Uint8List restored = await BackupEncryptionService.decryptFile(
        encrypted,
        'claveSegura1',
      );
      expect(utf8.decode(restored), 'contenido del respaldo');
    });
  });
}
