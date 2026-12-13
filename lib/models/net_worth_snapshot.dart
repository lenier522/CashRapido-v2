import 'package:hive/hive.dart';

part 'net_worth_snapshot.g.dart';

/// Foto mensual del patrimonio neto del usuario.
///
/// Se guarda un único registro por mes ([monthKey] con formato `yyyy-MM`), de
/// modo que registrar el mismo mes dos veces actualiza el valor en lugar de
/// duplicar el punto del gráfico.
@HiveType(typeId: 24)
class NetWorthSnapshot extends HiveObject {
  @HiveField(0)
  final String monthKey;

  @HiveField(1)
  final double value;

  @HiveField(2)
  final DateTime recordedAt;

  NetWorthSnapshot({
    required this.monthKey,
    required this.value,
    required this.recordedAt,
  });

  /// Clave de mes (`yyyy-MM`) para [date].
  static String monthKeyFor(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  NetWorthSnapshot copyWith({
    String? monthKey,
    double? value,
    DateTime? recordedAt,
  }) {
    return NetWorthSnapshot(
      monthKey: monthKey ?? this.monthKey,
      value: value ?? this.value,
      recordedAt: recordedAt ?? this.recordedAt,
    );
  }
}
