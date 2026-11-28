/// Registro de un cambio guardado en una tasa de cambio.
///
/// Cada vez que se crea o modifica un par de monedas se añade una entrada con
/// el valor que tenía la tasa en ese momento. Las tasas eliminadas no generan
/// registros: el historial conserva valores, no bajas.
class ExchangeRateHistoryEntry {
  const ExchangeRateHistoryEntry({
    required this.fromCode,
    required this.toCode,
    required this.rate,
    required this.savedAt,
  });

  /// Código de la moneda de origen (ej. `USD`).
  final String fromCode;

  /// Código de la moneda de destino (ej. `CUP`).
  final String toCode;

  /// Cuántas unidades de [toCode] equivalían a una de [fromCode].
  final double rate;

  /// Momento en que se guardó la tasa.
  final DateTime savedAt;

  /// `true` cuando el registro tiene un par válido y una tasa positiva.
  bool get isValid =>
      fromCode.isNotEmpty &&
      toCode.isNotEmpty &&
      fromCode != toCode &&
      rate.isFinite &&
      rate > 0;

  /// Tasa inversa (`toCode -> fromCode`).
  double get inverseRate => rate > 0 ? 1 / rate : 0;

  /// Variación porcentual de esta tasa frente a [previous].
  ///
  /// Devuelve `null` si los registros no son válidos o no pertenecen al mismo
  /// par. Cuando el registro anterior está guardado en sentido inverso se
  /// convierte primero a la dirección de esta entrada, para que `300 USD/CUP`
  /// frente a `0,003 CUP/USD` se compare como una bajada real.
  double? variationFrom(ExchangeRateHistoryEntry previous) {
    if (!isValid || !previous.isValid || !samePair(previous)) return null;

    final double previousRate =
        previous.fromCode == fromCode && previous.toCode == toCode
        ? previous.rate
        : previous.inverseRate;
    if (!previousRate.isFinite || previousRate <= 0) return null;

    return ((rate - previousRate) / previousRate) * 100;
  }

  /// `true` si [other] pertenece al mismo par, sin importar la dirección.
  bool samePair(ExchangeRateHistoryEntry other) =>
      (fromCode == other.fromCode && toCode == other.toCode) ||
      (fromCode == other.toCode && toCode == other.fromCode);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'from': fromCode,
    'to': toCode,
    'rate': rate,
    'saved_at': savedAt.toIso8601String(),
  };

  factory ExchangeRateHistoryEntry.fromJson(Map<String, dynamic> json) {
    final dynamic rawRate = json['rate'];
    return ExchangeRateHistoryEntry(
      fromCode: (json['from'] as String? ?? '').trim().toUpperCase(),
      toCode: (json['to'] as String? ?? '').trim().toUpperCase(),
      rate: rawRate is num
          ? rawRate.toDouble()
          : double.tryParse('$rawRate') ?? 0,
      savedAt:
          DateTime.tryParse(json['saved_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  @override
  String toString() => '1 $fromCode = $rate $toCode ($savedAt)';
}
