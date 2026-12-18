import 'package:hive/hive.dart';

part 'saving_goal.g.dart';

/// Meta de ahorro del usuario.
///
/// Guarda cuánto quiere ahorrar ([targetAmount]), cuánto lleva
/// ([currentAmount]) y, opcionalmente, una fecha límite ([deadline]). El
/// progreso se calcula siempre a partir de esos dos importes para que no haya
/// valores derivados que puedan quedar desincronizados.
@HiveType(typeId: 23)
class SavingGoal extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final double targetAmount;

  @HiveField(3)
  final double currentAmount;

  @HiveField(4)
  final String currency;

  @HiveField(5)
  final DateTime? deadline;

  @HiveField(6)
  final DateTime createdAt;

  @HiveField(7)
  final int colorValue;

  SavingGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    this.currentAmount = 0,
    required this.currency,
    this.deadline,
    required this.createdAt,
    required this.colorValue,
  });

  /// Progreso normalizado entre 0 y 1.
  ///
  /// Una meta sin objetivo válido se considera en 0 y una meta alcanzada se
  /// recorta en 1 para que la barra de progreso nunca se desborde.
  double get progress {
    if (targetAmount <= 0) return 0;
    return (currentAmount / targetAmount).clamp(0.0, 1.0);
  }

  /// Porcentaje cumplido, redondeado para mostrarlo en la interfaz.
  int get progressPercent => (progress * 100).round();

  /// `true` cuando ya se alcanzó (o superó) el objetivo.
  bool get isCompleted => targetAmount > 0 && currentAmount >= targetAmount;

  /// Cantidad que falta para alcanzar la meta (nunca negativa).
  double get remaining =>
      targetAmount > currentAmount ? targetAmount - currentAmount : 0;

  /// Nivel de hito alcanzado (0, 50, 75 o 100) según el progreso actual.
  int get milestoneLevel {
    final int percent = progressPercent;
    if (percent >= 100) return 100;
    if (percent >= 75) return 75;
    if (percent >= 50) return 50;
    return 0;
  }

  /// Ahorro mensual sugerido para llegar a la meta.
  ///
  /// Si hay fecha límite usa los meses restantes hasta ella; si no, usa el
  /// ritmo actual desde la creación (cuando hay aportes). Devuelve `null` si
  /// no se puede calcular una sugerencia útil.
  double? suggestedMonthlySaving(DateTime now) {
    if (isCompleted || remaining <= 0) return null;
    if (deadline != null) {
      final int months = _monthsRemaining(now, deadline!);
      return remaining / months;
    }
    final int elapsedDays = now.difference(createdAt).inDays;
    // Evita predicciones absurdas en metas recién creadas: exige historial mínimo.
    if (currentAmount <= 0 || elapsedDays < 30) return null;
    final double rate = currentAmount / (elapsedDays / 30);
    if (rate <= 0) return null;
    return rate;
  }

  /// Fecha estimada de cumplimiento.
  ///
  /// Solo estima cuando no hay fecha límite y ya existe historial suficiente
  /// de aportes. Con fecha límite la propia fecha límite es la referencia.
  DateTime? estimatedCompletionDate(DateTime now) {
    if (isCompleted) return null;
    if (deadline != null) return null;
    final int elapsedDays = now.difference(createdAt).inDays;
    if (currentAmount <= 0 || elapsedDays < 30) return null;
    final double rate = currentAmount / (elapsedDays / 30);
    if (rate <= 0) return null;
    final double monthsNeeded = remaining / rate;
    final int days = (monthsNeeded * 30).ceil().clamp(1, 36500);
    return DateTime(now.year, now.month, now.day).add(Duration(days: days));
  }

  static int _monthsRemaining(DateTime from, DateTime deadline) {
    final DateTime start = DateTime(from.year, from.month, 1);
    final DateTime end = DateTime(deadline.year, deadline.month, 1);
    int months = (end.year - start.year) * 12 + (end.month - start.month) + 1;
    if (months < 1) months = 1;
    return months;
  }

  SavingGoal copyWith({
    String? id,
    String? name,
    double? targetAmount,
    double? currentAmount,
    String? currency,
    DateTime? deadline,
    bool clearDeadline = false,
    DateTime? createdAt,
    int? colorValue,
  }) {
    return SavingGoal(
      id: id ?? this.id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      currentAmount: currentAmount ?? this.currentAmount,
      currency: currency ?? this.currency,
      deadline: clearDeadline ? null : (deadline ?? this.deadline),
      createdAt: createdAt ?? this.createdAt,
      colorValue: colorValue ?? this.colorValue,
    );
  }
}
