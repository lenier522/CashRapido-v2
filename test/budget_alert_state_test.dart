import 'package:cashrapido/services/budget_alert_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BudgetAlertState', () {
    test('compone la entrada con período y nivel', () {
      expect(
        BudgetAlertState.entryFor(now: DateTime(2026, 12, 13), level: 80),
        '2026-12:80',
      );
      expect(
        BudgetAlertState.entryFor(now: DateTime(2026, 1, 2), level: 100),
        '2026-1:100',
      );
    });

    test('extrae período y nivel de una entrada válida', () {
      expect(BudgetAlertState.periodOf('2026-12:80'), '2026-12');
      expect(BudgetAlertState.levelOf('2026-12:80'), 80);
    });

    test('devuelve null con entradas vacías o corruptas', () {
      expect(BudgetAlertState.periodOf(null), isNull);
      expect(BudgetAlertState.periodOf('basura'), isNull);
      expect(BudgetAlertState.levelOf('basura'), isNull);
      expect(BudgetAlertState.levelOf('2026-12:no'), isNull);
    });

    test('notifica cuando no hay historial', () {
      expect(
        BudgetAlertState.isNewLevel(previous: null, period: '2026-12', level: 80),
        isTrue,
      );
    });

    test('no repite el mismo nivel en el mismo mes', () {
      expect(
        BudgetAlertState.isNewLevel(
          previous: '2026-12:80',
          period: '2026-12',
          level: 80,
        ),
        isFalse,
      );
    });

    test('notifica al cruzar del 80 % al 100 %', () {
      expect(
        BudgetAlertState.isNewLevel(
          previous: '2026-12:80',
          period: '2026-12',
          level: 100,
        ),
        isTrue,
      );
    });

    test('no vuelve a notificar el 100 % en el mismo mes', () {
      expect(
        BudgetAlertState.isNewLevel(
          previous: '2026-12:100',
          period: '2026-12',
          level: 100,
        ),
        isFalse,
      );
    });

    test('al cambiar de mes el nivel vuelve a notificarse', () {
      expect(
        BudgetAlertState.isNewLevel(
          previous: '2026-11:100',
          period: '2026-12',
          level: 80,
        ),
        isTrue,
      );
      expect(
        BudgetAlertState.periodOf('2026-11:100'),
        isNot('2026-12'),
      );
    });

    test('un nivel inferior al guardado no notifica', () {
      expect(
        BudgetAlertState.isNewLevel(
          previous: '2026-12:100',
          period: '2026-12',
          level: 80,
        ),
        isFalse,
      );
    });

    test('una entrada corrupta se trata como sin historial', () {
      expect(
        BudgetAlertState.isNewLevel(
          previous: 'basura',
          period: '2026-12',
          level: 80,
        ),
        isTrue,
      );
    });
  });
}
