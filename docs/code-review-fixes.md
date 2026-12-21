# Plan de arreglo — rama `redesign/cashrapido-2`

Hallazgos de la revisión de código **específicos de la rama de rediseño** (verificados contra el código de `main`: los archivos/mecanismos de estos 5 no existen o funcionan distinto en la rama base).

Los hallazgos 1 y 2 fueron verificados ejecutando reproducciones del código real de producción. La suite de tests de la rama (96 tests) pasa completa: **ninguno de estos fallos lo detecta hoy**.

> Los hallazgos preexistentes en `main` (respaldo con cajas abiertas, edición que recorta importes en silencio, navegación que salta meses, paywall a exentos, eje del gráfico) quedaron fuera de este documento por decisión del usuario.

---

## 1. Bug de horario de verano en el agregador de estadísticas ✅ ARREGLADO

- **Archivo:** `lib/services/stats_aggregator.dart:36`
- **Tipo:** Correctitud · **Verificado:** sí (ejecutando el bucle real)
- **Origen:** nuevo de la rama — el archivo no existe en `main`
- **Estado:** ✅ **Arreglado** (2026-12-20) — `lastDayOfMonth` ahora usa `DateTime(y, m+1, 0)` y `dailyTotals` avanza el cursor por componentes de calendario. Verificado en `Europe/Madrid`, `America/Havana` y `America/New_York`: marzo 2026 ahora emite 31 días (antes 30). Suite completa: 143/143 tests pasan.

**Problema:** En los meses con cambio de hora, el último día del mes desaparece del calendario y de la proyección.

- `lastDayOfMonth` usa `DateTime(y, m+1, 1).subtract(Duration(days: 1))` y Dart resta **tiempo absoluto**, así que en marzo de 2026 (cambio de hora) devuelve el día 30 y `daysInMonth` dice 30.
- `dailyTotals` avanza el cursor con `add(Duration(days: 1))`, que tras el cambio de hora cae a las 23:00/01:00; esos `DayTotals` ya no comparan `==` con los días a medianoche que usa el calendario.

**Escenario de fallo (verificado):** en `Europe/Madrid`, `America/Havana` y `America/New_York`, `dailyTotals` para marzo de 2026 emite 30 días (falta el 31). Un movimiento del 31/03 queda fuera del calendario y de la proyección mensual, y desde el día del cambio la selección/resaltado del día compara 01:00 con 00:00 y deja de funcionar.

**Fix:**

```dart
static DateTime lastDayOfMonth(DateTime date) =>
    DateTime(date.year, date.month + 1, 0); // constructor: sin aritmética de Duration

// y avanzar el cursor por componentes, no por Duration:
cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
```

---

## 2. La vista semanal pierde el lunes y desplaza todas las barras un día ✅ ARREGLADO

- **Archivo:** `lib/screens/stats_screen.dart:2850`
- **Tipo:** Correctitud · **Verificado:** sí · **Regresión vs `main`**
- **Origen:** regresión del rediseño — el código de `main` normalizaba ambos extremos a medianoche y no tenía este fallo
- **Estado:** ✅ **Arreglado** (2026-12-20) — `_startOfWeek` ahora normaliza con `_day()` (medianoche). Verificado: el lunes queda dentro del período (antes era excluido) y los cubos del eje ya no se desplazan un día. Suite completa: 143/143 tests pasan.

**Problema:** `_startOfWeek` devuelve `date.subtract(Duration(days: weekday - 1))` conservando la hora de `_selectedDate` (que es `DateTime.now()`), y `_filter` compara días normalizados a medianoche contra ese inicio con hora, excluyendo el primer día. `_bucketIndexOf`/`_buckets` usan la misma referencia sin normalizar, así que el martes cae en el cubo del lunes.

**Escenario de fallo (verificado):** con `_selectedDate = 16/12/2026 14:32`: un movimiento del lunes 14/12 queda excluido (`_day(t).isBefore(period.start) == true`) y los índices de cubo salen 0 para el martes y 5 para el domingo, desplazando toda la gráfica un día.

**Fix:** envolver `_startOfWeek` con `dayOf()` y usar el resultado normalizado en `_currentPeriod`, `_previousPeriod` y `_buckets`:

```dart
DateTime _startOfWeek(DateTime date) =>
    dayOf(date.subtract(Duration(days: date.weekday - 1)));
```

---

## 3. La importación de estados de cuenta ignora la moneda del archivo ✅ ARREGLADO

- **Archivo:** `lib/screens/statement_import_screen.dart:500`
- **Tipo:** Correctitud (datos financieros) · **Verificado:** leyendo el único call-site y la ruta de guardado
- **Origen:** nuevo de la rama — el archivo no existe en `main`
- **Estado:** ✅ **Arreglado** (2026-12-20) — `_import()` ahora convierte el importe del archivo a la moneda de la cuenta con `provider.convertCurrency(item.amount, item.currency, account.currency)` antes de guardarlo. Verificado: −12.50 USD → −4000 CUP con tasa 320; sin tasa configurada el importe queda sin convertir (comportamiento histórico). Suite completa: 143/143 tests pasan.

**Problema:** Al importar un estado de cuenta, la moneda leída del archivo se ignora y el movimiento se guarda con la moneda de la cuenta elegida (`currency: account.currency`, línea 500), aunque la vista previa muestra la moneda del archivo (`_PreviewRow` usa `item.currency`, línea 612). Un extracto en USD importado a una cuenta CUP crea movimientos con el importe numérico **sin convertir ni etiquetar**.

**Escenario de fallo:** CSV con columna `currency=USD` y cargos de −12.50: la previa muestra «−12.50 USD» pero se guarda `currency: account.currency ('CUP')`, así que las estadísticas lo suman como 12.50 CUP en lugar de convertirlo (~320 CUP), corrompiendo los totales del mes.

**Fix:** pasar `item.currency` a `addTransaction` (o convertir el importe a la moneda de la cuenta con `convertCurrency` y avisar), y que la previa muestre lo que realmente se guardará.

---

## 4. El recorte de 120 fotos de patrimonio puede borrar registros equivocados ✅ ARREGLADO

- **Archivo:** `lib/providers/app_provider.dart:3215-3219`
- **Tipo:** Correctitud (pérdida de datos)
- **Origen:** nuevo de la rama — el módulo de patrimonio neto no existe en `main`
- **Estado:** ✅ **Arreglado** (2026-12-20) — el recorte ahora mapea `monthKey → clave real de la caja` (`box.keys`) y elimina **esas** claves, en vez de borrar las posiciones 0..N que dejaban caja y memoria inconsistentes tras `pullNow`/restauración. Verificado con reproducción (130 fotos en orden arbitrario): la lógica vieja dejaba caja y memoria inconsistentes; la nueva las mantiene consistentes y elimina exactamente los 10 más antiguos. Suite completa: 143/143 tests pasan.

**Problema:** El recorte a 120 snapshots ordena la lista en memoria por `monthKey` (`copy.sort`), pero `deleteAll` elimina por claves de caja `0..removeCount-1` (orden de **inserción**), y `sublist` descarta otros N por `monthKey`:

```dart
final int removeCount = _netWorthSnapshots.length - 120;
await _netWorthBox.deleteAll(List<int>.generate(removeCount, (i) => i));
_netWorthSnapshots = _netWorthSnapshots.sublist(removeCount);
```

El orden de la caja deja de coincidir tras `pullNow`/restauración, porque `cloud_export_data` agrega con `jsonb_agg` sin `ORDER BY`.

**Escenario de fallo:** usuario con más de 120 fotos restaura desde la nube en un dispositivo nuevo: las filas llegan en orden arbitrario, el recorte borra claves `0..N` que pueden ser fotos recientes mientras la lista en memoria conserva otras; al reiniciar la app desaparecen puntos recientes del gráfico de patrimonio.

**Fix:** mapear `monthKey → key` real de la caja (`box.keys`) y eliminar **esas** claves, o reescribir la caja entera tras podar.

---

## 5. Transferencia interna falla en silencio cuando una cuenta está bloqueada por la prueba ✅ ARREGLADO

- **Archivo:** `lib/screens/home_screen.dart:1200` (call-site de `transferBetweenCards`, que lanza `Exception` en `app_provider.dart:2105`)
- **Tipo:** Correctitud (UX / errores no capturados)
- **Origen:** mixto — el call-site sin `await`/`catch` ya existía en `main`, pero el `throw` por cuenta bloqueada es nuevo del rediseño, así que el fallo solo se dispara en esta rama
- **Estado:** ✅ **Arreglado** (2026-12-20) — el call-site ahora captura la Exception con `.catchError` y muestra `account_locked_license` (string ya existente en ES/EN/FR), y el dropdown de destino filtra las cuentas bloqueadas con `!provider.isAccountBlockedByTrial(c)` para que no aparezcan como opción. Suite completa: 143/143 tests pasan.

**Problema:** El único call-site llama sin `await` ni `catch`, y el desplegable de destino ni siquiera filtra las cuentas bloqueadas por prueba. El usuario confirma, el diálogo se cierra y no ocurre nada ni ve ningún error.

**Escenario de fallo:** tras expirar la prueba sin plan y con 2 cuentas: el usuario elige como destino una cuenta secundaria (aparece en la lista) y pulsa confirmar; la Future lanza «Una de las cuentas está bloqueada…», nadie la captura y la transferencia no se ejecuta sin aviso.

**Fix:**

```dart
try {
  await provider.transferBetweenCards(...);
} catch (e) {
  if (mounted) CashSnack.error(context, e.toString());
}
```

y filtrar el dropdown con `!provider.isAccountBlockedByTrial(c)`.

---

## Orden sugerido de arreglo

| # | Hallazgo | Esfuerzo | Riesgo si no se arregla |
|---|----------|----------|------------------------|
| ~~1~~ | ~~DST en stats aggregator~~ | ✅ **Arreglado** | ~~Datos de estadísticas incorrectos~~ |
| ~~2~~ | ~~Semana pierde el lunes~~ | ✅ **Arreglado** | ~~Gráfica semanal desfasada~~ |
| ~~3~~ | ~~Moneda ignorada en importación~~ | ✅ **Arreglado** | ~~Totales mensuales corruptos~~ |
| ~~4~~ | ~~Recorte de 120 fotos~~ | ✅ **Arreglado** | ~~Pérdida de puntos recientes~~ |
| ~~5~~ | ~~Transferencia silenciosa~~ | ✅ **Arreglado** | ~~Usuario cree que transfirió~~ |

> Tras cada arreglo conviene añadir un test que lo cubra: la suite actual (96 tests) no detecta ninguno de estos fallos.