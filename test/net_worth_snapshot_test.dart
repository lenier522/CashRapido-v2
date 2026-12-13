import 'package:cashrapido/models/net_worth_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NetWorthSnapshot.monthKeyFor', () {
    test('usa el formato yyyy-MM con ceros a la izquierda', () {
      expect(NetWorthSnapshot.monthKeyFor(DateTime(2026, 1, 15)), '2026-01');
      expect(NetWorthSnapshot.monthKeyFor(DateTime(2026, 12, 31)), '2026-12');
    });

    test('agrupa cualquier día del mismo mes en la misma clave', () {
      expect(
        NetWorthSnapshot.monthKeyFor(DateTime(2026, 7, 1)),
        NetWorthSnapshot.monthKeyFor(DateTime(2026, 7, 28)),
      );
    });
  });

  group('NetWorthSnapshot.copyWith', () {
    test('actualiza el valor conservando el resto', () {
      final NetWorthSnapshot snapshot = NetWorthSnapshot(
        monthKey: '2026-12',
        value: 1000,
        recordedAt: DateTime(2026, 12, 13),
      );

      final NetWorthSnapshot updated = snapshot.copyWith(value: 1250);

      expect(updated.value, 1250);
      expect(updated.monthKey, '2026-12');
      expect(updated.recordedAt, DateTime(2026, 12, 13));
    });
  });
}
