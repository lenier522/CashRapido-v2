import 'package:cashrapido/providers/app_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  int at(int hour, [int minute = 0]) => hour * 60 + minute;

  group('AppProvider.isWithinSchedule', () {
    test('detecta una franja normal dentro del mismo día', () {
      // 09:00 – 17:00, consultado a las 12:00
      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(12),
          startMinutes: at(9),
          endMinutes: at(17),
        ),
        isTrue,
      );
    });

    test('queda fuera antes del inicio y en el límite final', () {
      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(8, 59),
          startMinutes: at(9),
          endMinutes: at(17),
        ),
        isFalse,
      );
      // El final de la franja ya se considera fuera.
      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(17),
          startMinutes: at(9),
          endMinutes: at(17),
        ),
        isFalse,
      );
    });

    test('acepta franjas que cruzan medianoche', () {
      // 19:00 – 07:00
      const int start = 19 * 60;
      const int end = 7 * 60;

      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(23),
          startMinutes: start,
          endMinutes: end,
        ),
        isTrue,
      );
      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(3),
          startMinutes: start,
          endMinutes: end,
        ),
        isTrue,
      );
      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(12),
          startMinutes: start,
          endMinutes: end,
        ),
        isFalse,
      );
    });

    test('inicio y fin iguales equivalen a todo el día', () {
      expect(
        AppProvider.isWithinSchedule(
          currentMinutes: at(12),
          startMinutes: at(7),
          endMinutes: at(7),
        ),
        isTrue,
      );
    });
  });
}
