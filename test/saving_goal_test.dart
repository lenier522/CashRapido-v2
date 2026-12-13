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
      expect(
        buildGoal(targetAmount: 100, currentAmount: 250).progress,
        1.0,
      );
    });

    test('vale cero si el objetivo no es válido', () {
      expect(buildGoal(targetAmount: 0, currentAmount: 50).progress, 0);
      expect(buildGoal(targetAmount: -10, currentAmount: 50).progress, 0);
    });
  });

  group('SavingGoal estado derivado', () {
    test('progressPercent redondea el porcentaje', () {
      final SavingGoal goal = buildGoal(
        targetAmount: 300,
        currentAmount: 100,
      );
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
}
