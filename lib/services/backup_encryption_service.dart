import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:pointycastle/export.dart'
    show
        AEADParameters,
        AESEngine,
        GCMBlockCipher,
        HMac,
        KeyParameter,
        PBKDF2KeyDerivator,
        Pbkdf2Parameters,
        SHA256Digest;

Future<Uint8List> _encryptInBackground(Map<String, Object> args) async {
  return BackupEncryptionService.encryptBytes(
    args['plain']! as Uint8List,
    args['password']! as String,
    iterations: args['iterations']! as int,
  );
}

Future<Uint8List> _decryptInBackground(Map<String, Object> args) async {
  return BackupEncryptionService.decryptBytes(
    args['data']! as Uint8List,
    args['password']! as String,
  );
}

/// Cifrado de copias de seguridad con una contraseña elegida por el usuario.
///
/// Formato del archivo `.crbak`:
/// ```
/// "CRBAK1" | iteraciones (4) | salt (16) | nonce (12) | tag GCM (16) | ciphertext
/// ```
///
/// La clave se deriva con PBKDF2-HMAC-SHA256 y se cifra con AES-256-GCM.
/// La contraseña nunca se guarda en la app: se pide al crear y al restaurar.
abstract final class BackupEncryptionService {
  static const String fileExtension = 'crbak';
  static const int defaultIterations = 210000;

  static const List<int> _magic = <int>[0x43, 0x52, 0x42, 0x41, 0x4B, 0x31];
  static const int _iterationsOffset = 6;
  static const int _saltOffset = 10;
  static const int _nonceOffset = 26;
  static const int _tagOffset = 38;
  static const int _payloadOffset = 54;

  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _tagLength = 16;
  static const int _keyLength = 32;
  static const int _tagBits = 128;

  /// `true` si el archivo empieza por la cabecera de un respaldo cifrado.
  ///
  /// Se comprueba por contenido y no por extensión para detectar copias
  /// renombradas accidentalmente.
  static bool isEncrypted(List<int> bytes) {
    if (bytes.length < _payloadOffset) return false;
    for (int i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    final int iterations = ByteData.sublistView(
      Uint8List.fromList(bytes),
      _iterationsOffset,
      _saltOffset,
    ).getUint32(0, Endian.big);
    return iterations >= 10000 && iterations <= 2000000;
  }

  /// Cifra [plain] y devuelve el archivo completo listo para guardar.
  static Uint8List encryptBytes(
    List<int> plain,
    String password, {
    int iterations = defaultIterations,
  }) {
    _validatePassword(password);
    _validateIterations(iterations);

    final Uint8List salt = _randomBytes(_saltLength);
    final Uint8List nonce = _randomBytes(_nonceLength);
    final Uint8List key = _deriveKey(password, salt, iterations);

    final GCMBlockCipher cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(KeyParameter(key), _tagBits, nonce, Uint8List(0)),
      );
    final Uint8List encrypted = cipher.process(Uint8List.fromList(plain));
    final Uint8List tag = cipher.mac;

    final BytesBuilder builder = BytesBuilder(copy: false)
      ..add(_magic)
      ..add(_uint32(iterations))
      ..add(salt)
      ..add(nonce)
      ..add(tag)
      ..add(encrypted);
    return builder.takeBytes();
  }

  /// Descifra un respaldo cifrado.
  ///
  /// Lanza [FormatException] si la cabecera no es válida y
  /// [InvalidPasswordException] si la contraseña o el archivo fue modificado.
  static Uint8List decryptBytes(List<int> data, String password) {
    if (!isEncrypted(data)) {
      throw const FormatException('No es un respaldo cifrado de CashRapido.');
    }
    _validatePassword(password);

    final Uint8List bytes = Uint8List.fromList(data);
    final int iterations = ByteData.sublistView(
      bytes,
      _iterationsOffset,
      _saltOffset,
    ).getUint32(0, Endian.big);
    final Uint8List salt = bytes.sublist(_saltOffset, _nonceOffset);
    final Uint8List nonce = bytes.sublist(_nonceOffset, _tagOffset);
    final Uint8List tag = bytes.sublist(_tagOffset, _payloadOffset);
    final Uint8List payload = bytes.sublist(_payloadOffset);

    if (tag.length != _tagLength) {
      throw const FormatException('Cabecera de respaldo cifrado incompleta.');
    }

    final Uint8List key = _deriveKey(password, salt, iterations);
    // GCM comprueba la etiqueta al terminar el proceso: cualquier cambio en
    // la cabecera o en los datos hace que `process` falle.
    final GCMBlockCipher cipher = GCMBlockCipher(AESEngine())
      ..init(
        false,
        AEADParameters(KeyParameter(key), _tagBits, nonce, Uint8List(0)),
      );
    try {
      return cipher.process(payload);
    } catch (_) {
      throw const InvalidPasswordException();
    }
  }

  /// Cifra [source] en [outputPath] y devuelve el archivo generado.
  static Future<File> encryptFile(
    File source,
    String password,
    String outputPath, {
    int iterations = defaultIterations,
  }) async {
    final Uint8List encrypted = await compute(
      _encryptInBackground,
      <String, Object>{
        'plain': await source.readAsBytes(),
        'password': password,
        'iterations': iterations,
      },
    );
    return File(outputPath).writeAsBytes(encrypted, flush: true);
  }

  /// Descifra [source] en memoria sin crear archivos temporales.
  static Future<Uint8List> decryptFile(File source, String password) async {
    return compute(
      _decryptInBackground,
      <String, Object>{
        'data': await source.readAsBytes(),
        'password': password,
      },
    );
  }

  static Uint8List _deriveKey(String password, Uint8List salt, int iterations) {
    final PBKDF2KeyDerivator derivator = PBKDF2KeyDerivator(
      HMac.withDigest(SHA256Digest()),
    );
    derivator.init(Pbkdf2Parameters(salt, iterations, _keyLength));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }

  static Uint8List _randomBytes(int length) {
    final Random random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }

  static Uint8List _uint32(int value) {
    final ByteData data = ByteData(4)..setUint32(0, value, Endian.big);
    return data.buffer.asUint8List();
  }

  static void _validatePassword(String password) {
    if (password.length < 8) {
      throw const FormatException(
        'La contraseña del respaldo debe tener al menos 8 caracteres.',
      );
    }
  }

  static void _validateIterations(int iterations) {
    if (iterations < 10000 || iterations > 2000000) {
      throw const FormatException('Iteraciones de cifrado no válidas.');
    }
  }
}

/// La contraseña no coincide o el archivo cifrado fue modificado.
class InvalidPasswordException implements Exception {
  const InvalidPasswordException();

  @override
  String toString() =>
      'InvalidPasswordException: contraseña incorrecta o archivo modificado';
}
