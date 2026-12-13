/// Reglas de vencimiento de las licencias locales.
///
/// La app guarda la fecha y hora exacta de vencimiento en
/// `license_expiration_date` (ISO-8601). Antes de la versión 2.9 esa clave no
/// existía y `license_activation_date` guardaba el momento de activación; al
/// leerlo se le sumaba la duración del plan.
///
/// Desde el commit 1612105, cuando no se recibe una fecha exacta (compras y
/// restauraciones de Apklis), la app empezó a guardar **el vencimiento** en
/// `license_activation_date`. Al arrancar se le volvía a sumar la duración,
/// por lo que un plan mensual duraba en realidad 60 días y uno anual 730.
///
/// El vencimiento se maneja con fecha y hora exactas (sin redondear al final
/// del día) para que coincida con lo que Apklis calcula en su servidor a partir
/// del instante de la compra. Este helper centraliza la interpretación para que
/// el proveedor y la prueba gratuita coincidan y para migrar los datos ya
/// guardados.
abstract final class LicenseExpiry {
  const LicenseExpiry._();

  /// Fecha a partir de la cual las versiones con el error escribían el
  /// vencimiento en `license_activation_date` (commit 1612105).
  static final DateTime buggyActivationFrom = DateTime(2026, 4, 3);

  /// Resuelve el vencimiento exacto a partir de los valores guardados.
  ///
  /// - [expirationRaw] (`license_expiration_date`) es la fuente principal y se
  ///   usa tal cual.
  /// - [activationRaw] (`license_activation_date`) es el formato anterior:
  ///   - si es anterior a [buggyActivationFrom], es una activación real y se
  ///     le suma [durationDays];
  ///   - si es igual o posterior, lo escribió la versión con el error y en
  ///     realidad ya es el vencimiento, así que se usa tal cual.
  ///
  /// Devuelve `null` cuando no hay ninguna fecha guardada.
  static DateTime? resolve({
    required int durationDays,
    String? expirationRaw,
    String? activationRaw,
  }) {
    final DateTime? expiration = _parse(expirationRaw);
    if (expiration != null) return expiration;

    final DateTime? legacy = _parse(activationRaw);
    if (legacy == null) return null;
    if (!legacy.isBefore(buggyActivationFrom)) return legacy;

    final int days = durationDays > 0 ? durationDays : 30;
    return legacy.add(Duration(days: days));
  }

  static DateTime? _parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }
}
