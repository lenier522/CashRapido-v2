/// Reglas de deduplicación de las alertas de presupuesto.
///
/// El estado se guarda en `SharedPreferences` como
/// `{categoryId: "yyyy-M:nivel"}`: la fecha evita repetir la alerta dentro del
/// mismo mes y el nivel permite avisar de nuevo cuando el gasto pasa del 80 %
/// al 100 %.
///
/// Estas funciones son puras para poder probarlas sin notificaciones ni
/// almacenamiento.
abstract final class BudgetAlertState {
  /// Entrada que se guarda para [categoryId] tras notificar [level].
  static String entryFor({required DateTime now, required int level}) {
    return '${now.year}-${now.month}:$level';
  }

  /// Período (`yyyy-M`) al que pertenece una entrada guardada.
  static String? periodOf(String? entry) {
    if (entry == null) return null;
    final List<String> parts = entry.split(':');
    if (parts.length != 2) return null;
    return parts[0];
  }

  /// Nivel notificado previamente para [entry], o `null` si no es válido.
  static int? levelOf(String? entry) {
    if (entry == null) return null;
    final List<String> parts = entry.split(':');
    if (parts.length != 2) return null;
    return int.tryParse(parts[1]);
  }

  /// Indica si [level] debe notificarse teniendo en cuenta [previous].
  ///
  /// Se notifica cuando no hay historial, cuando la entrada guardada es de otro
  /// período o cuando el nivel nuevo es mayor (80 -> 100). Un nivel igual o
  /// inferior no vuelve a notificarse en el mismo mes.
  static bool isNewLevel({
    required String? previous,
    required String period,
    required int level,
  }) {
    if (periodOf(previous) != period) return true;
    final int? lastLevel = levelOf(previous);
    if (lastLevel == null) return true;
    return level > lastLevel;
  }
}
