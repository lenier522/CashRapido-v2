import 'package:flutter_test/flutter_test.dart';

import 'package:cashrapido/licences/license_expiry.dart';

void main() {
  group('LicenseExpiry.resolve', () {
    test('conserva la fecha y hora exactas del vencimiento', () {
      final DateTime expiration = DateTime(2026, 12, 13, 10, 30, 15);

      final DateTime? resolved = LicenseExpiry.resolve(
        durationDays: 30,
        expirationRaw: expiration.toIso8601String(),
      );

      // Sin redondeo al final del día: coincide con Apklis, que cuenta desde
      // el instante exacto de la compra.
      expect(resolved, expiration);
    });

    test('una activación real anterior al error suma la duración', () {
      // En UTC para que el cálculo no dependa del horario de verano del equipo
      // donde corren las pruebas.
      final DateTime activation = DateTime.utc(2026, 3, 1, 9, 15);

      final DateTime? resolved = LicenseExpiry.resolve(
        durationDays: 30,
        activationRaw: activation.toIso8601String(),
      );

      expect(resolved, activation.add(const Duration(days: 30)));
    });

    test(
      'un valor escrito por la versión con el error ya es el vencimiento',
      () {
        final DateTime stored = DateTime(2026, 12, 13, 18, 42);

        final DateTime? resolved = LicenseExpiry.resolve(
          durationDays: 30,
          activationRaw: stored.toIso8601String(),
        );

        // No se le vuelven a sumar 30 días: ya era el vencimiento.
        expect(resolved, stored);
      },
    );

    test('sin fechas guardadas no hay vencimiento', () {
      expect(LicenseExpiry.resolve(durationDays: 30), isNull);
    });
  });
}
