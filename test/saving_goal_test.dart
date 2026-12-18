import 'package:cashrapido/models/saving_goal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SavingGoal buildGoal({
    double targetAmount = 1000,
    double currentAmount = 250,
  }) {
    return SavingGoal(
      id: 'goal-1',
      name: 'Vacaciones',
      targetAmount: targetAmount,
      currentAmount: currentAmount,
      currency: 'CUP',
      createdAt: DateTime(2026, 1, 1),
      colorValue: 0xFF18C96E,
    );
  }

  group('SavingGoal.progress', () {
    test('calcula la fracción acumulada', () {
      expect(buildGoal().progress, closeTo(0.25, 0.0001));
    });

    test('no se desborda al superar el objetivo', () {
      expect(buildGoal(targetAmount: 100, currentAmount: 250).progress, 1.0);
    });

    test('vale cero si el objetivo no es válido', () {
      expect(buildGoal(targetAmount: 0, currentAmount: 50).progress, 0);
      expect(buildGoal(targetAmount: -10, currentAmount: 50).progress, 0);
    });
  });

  group('SavingGoal estado derivado', () {
    test('progressPercent redondea el porcentaje', () {
      final SavingGoal goal = buildGoal(targetAmount: 300, currentAmount: 100);
      expect(goal.progressPercent, 33);
    });

    test('isCompleted es falso antes de alcanzar el objetivo', () {
      expect(buildGoal().isCompleted, isFalse);
    });

    test('isCompleted es verdadero al alcanzar o superar el objetivo', () {
      expect(buildGoal(currentAmount: 1000).isCompleted, isTrue);
      expect(buildGoal(currentAmount: 1200).isCompleted, isTrue);
    });

    test('remaining nunca es negativo', () {
      expect(buildGoal().remaining, 750);
      expect(buildGoal(currentAmount: 1000).remaining, 0);
      expect(buildGoal(currentAmount: 1500).remaining, 0);
    });
  });

  group('SavingGoal.copyWith', () {
    test('conserva los campos no indicados', () {
      final SavingGoal goal = buildGoal();
      final SavingGoal updated = goal.copyWith(currentAmount: 400);

      expect(updated.currentAmount, 400);
      expect(updated.name, goal.name);
      expect(updated.targetAmount, goal.targetAmount);
      expect(updated.currency, goal.currency);
    });

    test('clearDeadline elimina la fecha límite', () {
      final SavingGoal goal = SavingGoal(
        id: 'goal-2',
        name: 'Auto',
        targetAmount: 5000,
        currency: 'USD',
        deadline: DateTime(2027, 6, 1),
        createdAt: DateTime(2026, 2, 1),
        colorValue: 0xFF1FAF78,
      );

      expect(goal.copyWith(clearDeadline: true).deadline, isNull);
      expect(goal.copyWith().deadline, isNotNull);
    });
  });

  group('SavingGoal sugerencia y estimación', () {
    test('sin historial suficiente no estima para evitar valores absurdos', () {
      final SavingGoal goal = SavingGoal(
        id: 'g1',
        name: 'Meta',
        targetAmount: 1000,
        currentAmount: 100,
        currency: 'USD',
        createdAt: DateTime(2026, 12, 1),
        colorValue: 0,
      );
      final DateTime now = DateTime(2026, 12, 2);
      expect(goal.suggestedMonthlySaving(now), isNull);
      expect(goal.estimatedCompletionDate(now), isNull);
    });

    test('con historial suficiente estima por ritmo de aportes', () {
      final SavingGoal goal = SavingGoal(
        id: 'g2',
        name: 'Meta',
        targetAmount: 1000,
        currentAmount: 200,
        currency: 'USD',
        createdAt: DateTime(2026, 10, 1),
        colorValue: 0,
      );
      final DateTime now = DateTime(2026, 12, 1); // ~61 días
      final double? monthly = goal.suggestedMonthlySaving(now);
      final DateTime? estimated = goal.estimatedCompletionDate(now);
      expect(monthly, isNotNull);
      expect(monthly!, greaterThan(0));
      expect(estimated, isNotNull);
      expect(estimated!.isAfter(now), isTrue);
    });

    test(
      'con fecha límite sugiere ahorro mensual y no inventa fecha estimada',
      () {
        final SavingGoal goal = SavingGoal(
          id: 'g3',
          name: 'Meta',
          targetAmount: 1200,
          currentAmount: 0,
          currency: 'USD',
          deadline: DateTime(2027, 3, 1),
          createdAt: DateTime(2026, 12, 1),
          colorValue: 0,
        );
        final DateTime now = DateTime(2026, 12, 1);
        final double? monthly = goal.suggestedMonthlySaving(now);
        expect(monthly, isNotNull);
        expect(monthly!, greaterThan(0));
        expect(goal.estimatedCompletionDate(now), isNull);
      },
    );

    test('meta completada no devuelve sugerencia', () {
      final SavingGoal goal = buildGoal(targetAmount: 100, currentAmount: 100);
      expect(goal.suggestedMonthlySaving(DateTime(2026, 12, 1)), isNull);
      expect(goal.estimatedCompletionDate(DateTime(2026, 12, 1)), isNull);
    });
  });
}
