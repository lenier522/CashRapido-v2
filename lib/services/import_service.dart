import '../models/models.dart';

/// Movimiento leído de un estado de cuenta externo.
///
/// [amount] conserva el signo del archivo: negativo para cargos (gastos) y
/// positivo para abonos (ingresos). Es un valor puro en memoria: la pantalla de
/// importación decide la cuenta y la categoría antes de guardarlo.
class ImportedTransaction {
  const ImportedTransaction({
    required this.date,
    required this.description,
    required this.amount,
    required this.currency,
  });

  final DateTime date;
  final String description;
  final double amount;
  final String currency;

  bool get isExpense => amount < 0;
  double get absoluteAmount => amount.abs();
}

/// Resultado del análisis de un archivo de estado de cuenta.
class ImportParseResult {
  const ImportParseResult({
    required this.transactions,
    required this.skippedLines,
    required this.format,
  });

  const ImportParseResult.empty()
    : transactions = const <ImportedTransaction>[],
      skippedLines = 0,
      format = 'unknown';

  final List<ImportedTransaction> transactions;

  /// Líneas que no se pudieron interpretar (encabezados, totales, basura).
  final int skippedLines;

  /// `csv` u `ofx`, útil para mostrar el origen en la vista previa.
  final String format;
}

/// Lectura de estados de cuenta en CSV y OFX.
///
/// No toca Hive ni la interfaz: recibe el texto del archivo y devuelve datos
/// planos para poder probarlo con archivos reales de ejemplo. La conversión a
/// movimientos de la app la hace la pantalla de importación.
class ImportService {
  const ImportService();

  /// Analiza [content] detectando el formato por la extensión y, si no hay
  /// pista, por el contenido (`<OFX>` o un encabezado CSV).
  ImportParseResult parse(
    String content, {
    String? fileName,
    String defaultCurrency = 'CUP',
  }) {
    final String lowerName = (fileName ?? '').toLowerCase();
    final String head = content.trimLeft().toLowerCase();

    if (lowerName.endsWith('.ofx') ||
        lowerName.endsWith('.qfx') ||
        head.startsWith('<ofx') ||
        head.contains('<ofx>')) {
      return parseOfx(content, defaultCurrency: defaultCurrency);
    }
    return parseCsv(content, defaultCurrency: defaultCurrency);
  }

  // ───────────────────────────── CSV ─────────────────────────────

  /// Interpreta un CSV con o sin encabezado.
  ///
  /// Columnas reconocidas por nombre: fecha/date, descripción/concepto/memo,
  /// importe/monto/amount y moneda/currency. Sin encabezado se asume
  /// `fecha, descripción, importe` o `fecha, importe, descripción`.
  /// [columnMapping] permite mapeo manual (índices de columna).
  ImportParseResult parseCsv(
    String content, {
    String defaultCurrency = 'CUP',
    Map<String, int>? columnMapping,
  }) {
    final List<String> rawLines = content
        .split(RegExp(r'\r\n|\n|\r'))
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
    if (rawLines.isEmpty) return const ImportParseResult.empty();

    final String delimiter = _detectDelimiter(rawLines.first);
    final List<List<String>> rows = rawLines
        .map((String line) => _splitCsvLine(line, delimiter))
        .toList();

    final Map<String, int>? header = columnMapping ?? _mapHeader(rows.first);
    final bool usingManual = columnMapping != null;
    final int firstDataRow = (header == null || usingManual) ? 0 : 1;
    // Si el mapeo manual se aplicó sobre un CSV con encabezado detectado,
    // saltamos la fila de encabezado.
    final bool manualOverHeader = usingManual && _mapHeader(rows.first) != null;
    final int startRow = manualOverHeader ? 1 : firstDataRow;

    int dateIdx = header?['date'] ?? 0;
    int descIdx = header?['description'] ?? 1;
    int amountIdx = header?['amount'] ?? 2;
    int currencyIdx = header?['currency'] ?? -1;

    // Sin encabezado ni mapeo manual: adivina el orden de descripción/importe
    // según qué columna se puede interpretar como número.
    if (header == null && rows.first.length >= 3) {
      final bool secondIsAmount = _tryParseAmount(rows.first[1]) != null;
      final bool thirdIsAmount = _tryParseAmount(rows.first[2]) != null;
      if (secondIsAmount && !thirdIsAmount) {
        amountIdx = 1;
        descIdx = 2;
      }
    }

    final List<ImportedTransaction> parsed = <ImportedTransaction>[];
    int skipped = 0;

    for (int i = startRow; i < rows.length; i++) {
      final List<String> row = rows[i];
      if (row.length <= dateIdx || row.length <= descIdx) {
        skipped++;
        continue;
      }
      final DateTime? date = _tryParseDate(row[dateIdx]);
      final double? amount = amountIdx < row.length
          ? _tryParseAmount(row[amountIdx])
          : null;
      if (date == null || amount == null || amount == 0) {
        skipped++;
        continue;
      }
      final String description = row[descIdx].trim();
      if (description.isEmpty) {
        skipped++;
        continue;
      }
      final String currency = currencyIdx >= 0 && currencyIdx < row.length
          ? _normalizeCurrency(row[currencyIdx], defaultCurrency)
          : defaultCurrency;
      parsed.add(
        ImportedTransaction(
          date: date,
          description: description,
          amount: amount,
          currency: currency,
        ),
      );
    }

    return ImportParseResult(
      transactions: parsed,
      skippedLines: skipped,
      format: 'csv',
    );
  }

  /// Devuelve los encabezados/primera fila como nombres de columna para mapeo manual.
  List<String> csvHeaders(String content) {
    final List<String> rawLines = content
        .split(RegExp(r'\r\n|\n|\r'))
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
    if (rawLines.isEmpty) return const <String>[];
    final String delimiter = _detectDelimiter(rawLines.first);
    final List<String> first = _splitCsvLine(rawLines.first, delimiter);
    final bool hasHeader = _mapHeader(first) != null;
    if (hasHeader) return first;
    // Sin encabezado: nombres genéricos por índice.
    return List<String>.generate(first.length, (i) => 'Columna ${i + 1}');
  }

  /// Detecta un mapeo automático de columnas para CSV (o null si no hay encabezado).
  Map<String, int>? detectCsvMapping(String content) {
    final List<String> rawLines = content
        .split(RegExp(r'\r\n|\n|\r'))
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList();
    if (rawLines.isEmpty) return null;
    final String delimiter = _detectDelimiter(rawLines.first);
    final List<String> first = _splitCsvLine(rawLines.first, delimiter);
    return _mapHeader(first);
  }

  /// Indica si la primera fila parece encabezado.
  bool csvHasHeader(String content) => detectCsvMapping(content) != null;

  Map<String, int>? _mapHeader(List<String> row) {
    final Map<String, int> map = <String, int>{};
    for (int i = 0; i < row.length; i++) {
      final String key = _normalizeHeader(row[i]);
      if (_dateHeaders.contains(key)) {
        map['date'] = i;
      } else if (_descriptionHeaders.contains(key)) {
        map['description'] = i;
      } else if (_amountHeaders.contains(key)) {
        map['amount'] = i;
      } else if (_currencyHeaders.contains(key)) {
        map['currency'] = i;
      }
    }
    // Un encabezado válido necesita al menos fecha, descripción e importe.
    if (map.containsKey('date') &&
        map.containsKey('description') &&
        map.containsKey('amount')) {
      return map;
    }
    return null;
  }

  static const Set<String> _dateHeaders = <String>{
    'fecha',
    'date',
    'fechaoperacion',
    'fechamovimiento',
    'transactiondate',
    'posteddate',
  };

  static const Set<String> _descriptionHeaders = <String>{
    'descripcion',
    'description',
    'concepto',
    'detalle',
    'memo',
    'name',
    'referencia',
    'reference',
  };

  static const Set<String> _amountHeaders = <String>{
    'importe',
    'monto',
    'amount',
    'cantidad',
    'valor',
    'debito',
    'credito',
    'debit',
    'credit',
  };

  static const Set<String> _currencyHeaders = <String>{
    'moneda',
    'currency',
    'divisa',
  };

  String _normalizeHeader(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(RegExp(r'[\s_\-\.]'), '')
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ñ', 'n');
  }

  String _detectDelimiter(String headerLine) {
    final Map<String, int> counts = <String, int>{
      ',': headerLine.split(',').length - 1,
      ';': headerLine.split(';').length - 1,
      '\t': headerLine.split('\t').length - 1,
    };
    String best = ',';
    int bestCount = 0;
    counts.forEach((String key, int value) {
      if (value > bestCount) {
        best = key;
        bestCount = value;
      }
    });
    return best;
  }

  /// Divide una línea CSV respetando comillas dobles.
  List<String> _splitCsvLine(String line, String delimiter) {
    final List<String> result = <String>[];
    final StringBuffer current = StringBuffer();
    bool inQuotes = false;

    for (int i = 0; i < line.length; i++) {
      final String char = line[i];
      if (char == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          current.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (char == delimiter && !inQuotes) {
        result.add(current.toString().trim());
        current.clear();
      } else {
        current.write(char);
      }
    }
    result.add(current.toString().trim());
    return result;
  }

  // ───────────────────────────── OFX ─────────────────────────────

  /// Interpreta un OFX 1.x (SGML) o 2.x (XML).
  ///
  /// Sólo se interesan los bloques `<STMTTRN>`; los saldos y encabezados se
  /// ignoran. Es tolerante a archivos sin etiquetas de cierre, como es habitual
  /// en OFX 1.x.
  ImportParseResult parseOfx(String content, {String defaultCurrency = 'CUP'}) {
    final List<ImportedTransaction> parsed = <ImportedTransaction>[];
    int skipped = 0;

    final RegExp block = RegExp(
      r'<STMTTRN>([\s\S]*?)</STMTTRN>',
      caseSensitive: false,
    );
    final Iterable<RegExpMatch> matches = block.allMatches(content);
    final String currency = _extractOfxCurrency(content) ?? defaultCurrency;

    for (final RegExpMatch match in matches) {
      final String body = match.group(1) ?? '';
      final double? amount = _tryParseAmount(_ofxTag(body, 'TRNAMT') ?? '');
      final String dateRaw = _ofxTag(body, 'DTPOSTED') ?? '';
      final DateTime? date = _tryParseOfxDate(dateRaw);
      final String description =
          (_ofxTag(body, 'NAME') ??
                  _ofxTag(body, 'MEMO') ??
                  _ofxTag(body, 'PAYEE') ??
                  '')
              .trim();

      if (amount == null || amount == 0 || date == null) {
        skipped++;
        continue;
      }
      parsed.add(
        ImportedTransaction(
          date: date,
          description: description.isEmpty
              ? 'Movimiento importado'
              : description,
          amount: amount,
          currency: currency,
        ),
      );
    }

    return ImportParseResult(
      transactions: parsed,
      skippedLines: skipped,
      format: 'ofx',
    );
  }

  String? _ofxTag(String body, String tag) {
    final RegExp withClose = RegExp(
      '<$tag>([\\s\\S]*?)</$tag>',
      caseSensitive: false,
    );
    final RegExpMatch? closed = withClose.firstMatch(body);
    if (closed != null) return closed.group(1)?.trim();

    // OFX 1.x suele cerrar con la etiqueta de la línea siguiente.
    final RegExp open = RegExp('<$tag>([^<\\r\\n]+)', caseSensitive: false);
    final RegExpMatch? loose = open.firstMatch(body);
    return loose?.group(1)?.trim();
  }

  String? _extractOfxCurrency(String content) {
    final String? raw = _ofxTag(content, 'CURDEF');
    if (raw == null || raw.isEmpty) return null;
    return _normalizeCurrency(raw, 'CUP');
  }

  DateTime? _tryParseOfxDate(String raw) {
    final String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) return null;
    final int? year = int.tryParse(digits.substring(0, 4));
    final int? month = int.tryParse(digits.substring(4, 6));
    final int? day = int.tryParse(digits.substring(6, 8));
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return DateTime(year, month, day);
  }

  // ─────────────────────── Normalización de valores ───────────────────────

  /// Convierte un importe en texto a `double`.
  ///
  /// Acepta `-12,50`, `(12.50)`, `1.234,56`, `1,234.56`, símbolos de moneda y
  /// espacios finos. Devuelve `null` si no hay un número reconocible.
  double? _tryParseAmount(String raw) {
    String text = raw.trim();
    if (text.isEmpty) return null;

    bool negative = false;
    if (text.startsWith('(') && text.endsWith(')')) {
      negative = true;
      text = text.substring(1, text.length - 1);
    }

    text = text
        .replaceAll(RegExp(r'[^0-9,\.\-+]'), '')
        .replaceAll(RegExp(r'[\s\u00A0\u202F]'), '');

    if (text.isEmpty) return null;
    if (text.startsWith('-')) {
      negative = true;
      text = text.substring(1);
    } else if (text.startsWith('+')) {
      text = text.substring(1);
    }
    if (text.isEmpty) return null;

    final int lastComma = text.lastIndexOf(',');
    final int lastDot = text.lastIndexOf('.');

    if (lastComma > -1 && lastDot > -1) {
      // El separador decimal es el que aparece al final.
      if (lastComma > lastDot) {
        text = text.replaceAll('.', '').replaceAll(',', '.');
      } else {
        text = text.replaceAll(',', '');
      }
    } else if (lastComma > -1) {
      // Una sola coma: decimal si no agrupa exactamente 3 dígitos.
      final int decimals = text.length - lastComma - 1;
      if (decimals == 3 && !text.contains(RegExp(r',\d{1,2}$'))) {
        text = text.replaceAll(',', '');
      } else {
        text = text.replaceAll(',', '.');
      }
    } else if (lastDot > -1) {
      final int decimals = text.length - lastDot - 1;
      if (decimals == 3 && !text.contains(RegExp(r'\.\d{1,2}$'))) {
        text = text.replaceAll('.', '');
      }
    }

    final double? value = double.tryParse(text);
    if (value == null) return null;
    return negative ? -value.abs() : value;
  }

  DateTime? _tryParseDate(String raw) {
    final String text = raw.trim();
    if (text.isEmpty) return null;

    // ISO con hora: 2024-01-31T10:00:00 o 2024-01-31 10:00
    final RegExpMatch? iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})')
        .firstMatch(text);
    if (iso != null) {
      return _buildDate(iso.group(1)!, iso.group(2)!, iso.group(3)!);
    }

    // Formatos con barras o puntos: dd/MM/yyyy o MM/dd/yyyy.
    final RegExpMatch? slash = RegExp(
      r'^(\d{1,2})[\/\.\-](\d{1,2})[\/\.\-](\d{2,4})',
    ).firstMatch(text);
    if (slash != null) {
      final String a = slash.group(1)!;
      final String b = slash.group(2)!;
      final String yearRaw = slash.group(3)!;
      final int? first = int.tryParse(a);
      final int? second = int.tryParse(b);
      if (first == null || second == null) return null;

      // Si el primero supera 12 es día; si el segundo supera 12 es mes.
      final bool dayFirst = first > 12 || (second <= 12 && first <= 12);
      final String day = dayFirst ? a : b;
      final String month = dayFirst ? b : a;
      return _buildDate(yearRaw, month, day);
    }

    // Compacto yyyyMMdd.
    final String digits = text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length == 8) {
      return _buildDate(
        digits.substring(0, 4),
        digits.substring(4, 6),
        digits.substring(6, 8),
      );
    }

    return null;
  }

  DateTime? _buildDate(String yearRaw, String monthRaw, String dayRaw) {
    int? year = int.tryParse(yearRaw);
    final int? month = int.tryParse(monthRaw);
    final int? day = int.tryParse(dayRaw);
    if (year == null || month == null || day == null) return null;
    if (year < 100) year += 2000;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final DateTime date = DateTime(year, month, day);
    // Rechaza fechas imposibles como 31/02.
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  String _normalizeCurrency(String raw, String fallback) {
    final String value = raw.trim().toUpperCase();
    if (value.isEmpty) return fallback;
    if (value.contains('USD') || value.contains('US\$') || value == '\$') {
      return 'USD';
    }
    if (value.contains('EUR') || value.contains('€')) return 'EUR';
    if (value.contains('CUP') || value.contains('MN')) return 'CUP';
    if (value.length == 3 && RegExp(r'^[A-Z]{3}$').hasMatch(value)) {
      return value;
    }
    return fallback;
  }

  // ───────────────────────── Categorización ─────────────────────────

  /// Diccionario de palabras clave para sugerir una categoría por nombre.
  ///
  /// La comparación es en minúsculas y sin acentos, tanto contra la descripción
  /// del movimiento como contra el nombre de la categoría del usuario. Si nada
  /// coincide se devuelve `null` y la pantalla conserva la primera categoría
  /// válida.
  static const Map<String, List<String>> _keywords = <String, List<String>>{
    'food': <String>[
      'restaurante',
      'restaurant',
      'comida',
      'food',
      'super',
      'supermarket',
      'mercado',
      'cafe',
      'cafeteria',
      'pizza',
      'burger',
      'almuerzo',
      'cena',
      'uber eats',
      'glovo',
      'pedidosya',
    ],
    'home': <String>[
      'alquiler',
      'rent',
      'hipoteca',
      'mortgage',
      'electricidad',
      'electricity',
      'agua',
      'water',
      'gas',
      'internet',
      'telefono',
      'telefonia',
      'hogar',
      'home',
      'limpieza',
    ],
    'transport': <String>[
      'gasolina',
      'fuel',
      'gasolinera',
      'combustible',
      'taxi',
      'uber',
      'autobus',
      'bus',
      'metro',
      'tren',
      'transport',
      'transporte',
      'peaje',
      'parking',
      'estacionamiento',
    ],
    'salary': <String>[
      'salario',
      'salary',
      'nomina',
      'payroll',
      'sueldo',
      'pago de nomina',
      'deposito de nomina',
    ],
    'business': <String>[
      'negocio',
      'business',
      'venta',
      'sale',
      'factura',
      'invoice',
      'cliente',
      'customer',
    ],
    'health': <String>[
      'farmacia',
      'pharmacy',
      'medico',
      'medical',
      'hospital',
      'clinica',
      'salud',
      'health',
      'dentista',
      'dentist',
    ],
    'entertainment': <String>[
      'cine',
      'cinema',
      'movie',
      'netflix',
      'spotify',
      'suscripcion',
      'subscription',
      'juego',
      'game',
      'concierto',
      'entrada',
    ],
    'shopping': <String>[
      'tienda',
      'store',
      'shop',
      'amazon',
      'compra',
      'shopping',
      'ropa',
      'clothing',
      'zapatos',
      'electronic',
    ],
    'transfer': <String>[
      'transferencia',
      'transfer',
      'transfermovil',
      'envio',
      'remesa',
      'deposito',
      'deposit',
    ],
  };

  /// Sugiere el `id` de una categoría para [description].
  ///
  /// [categories] debe venir ya filtrada por el flujo (gasto o ingreso). Se
  /// prioriza una coincidencia por nombre de categoría; si no, se usa el
  /// diccionario de palabras clave. Devuelve `null` cuando no hay coincidencia.
  String? suggestCategoryId(String description, List<Category> categories) {
    if (categories.isEmpty) return null;
    final String text = _normalizeText(description);

    // 1. Coincidencia directa con el nombre que el usuario puso a su categoría.
    for (final Category category in categories) {
      final String name = _normalizeText(category.name);
      if (name.isEmpty) continue;
      if (text.contains(name) || name.contains(text)) {
        return category.id;
      }
    }

    // 2. Diccionario de conceptos → grupo → categoría por nombre.
    for (final MapEntry<String, List<String>> entry in _keywords.entries) {
      for (final String keyword in entry.value) {
        if (!text.contains(keyword)) continue;
        for (final Category category in categories) {
          final String name = _normalizeText(category.name);
          if (_keywords[entry.key]!.any((String k) => name.contains(k)) ||
              _categoryAliases(entry.key).any((String k) => name.contains(k))) {
            return category.id;
          }
        }
      }
    }
    return null;
  }

  List<String> _categoryAliases(String group) {
    switch (group) {
      case 'food':
        return <String>['comida', 'aliment', 'food', 'restaurant'];
      case 'home':
        return <String>['hogar', 'casa', 'home', 'servicio'];
      case 'transport':
        return <String>['transporte', 'transport', 'vehiculo', 'auto'];
      case 'salary':
        return <String>['salario', 'salary', 'ingreso', 'nomina'];
      case 'business':
        return <String>['negocio', 'business', 'venta'];
      case 'health':
        return <String>['salud', 'health', 'medic'];
      case 'entertainment':
        return <String>['ocio', 'entret', 'entretenimiento'];
      case 'shopping':
        return <String>['compra', 'shopping', 'tienda'];
      case 'transfer':
        return <String>['transfer', 'movil'];
      default:
        return const <String>[];
    }
  }

  String _normalizeText(String raw) {
    return raw
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('ñ', 'n');
  }

  // ───────────────────────── Duplicados ─────────────────────────

  /// Huella estable de un movimiento para detectar duplicados.
  ///
  /// Usa fecha, importe en centavos y descripción normalizada. No depende de
  /// la categoría ni de la cuenta, porque el mismo cargo puede haberse
  /// registrado a mano con otra clasificación.
  static String fingerprint(DateTime date, double amount, String title) {
    final String day =
        '${date.year.toString().padLeft(4, '0')}'
        '${date.month.toString().padLeft(2, '0')}'
        '${date.day.toString().padLeft(2, '0')}';
    final int cents = (amount * 100).round();
    final String normalizedTitle = title
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '$day|$cents|$normalizedTitle';
  }

  /// Filtra [incoming] dejando sólo los movimientos que no existen ya.
  ///
  /// [existing] suele ser la lista actual de movimientos de la app. También
  /// elimina duplicados internos del propio archivo.
  List<ImportedTransaction> filterDuplicates(
    List<ImportedTransaction> incoming,
    Iterable<InternalTransaction> existing,
  ) {
    final Set<String> seen = existing
        .map((InternalTransaction t) => fingerprint(t.date, t.amount, t.title))
        .toSet();

    final List<ImportedTransaction> unique = <ImportedTransaction>[];
    for (final ImportedTransaction item in incoming) {
      final String key = fingerprint(item.date, item.amount, item.description);
      if (seen.contains(key)) continue;
      seen.add(key);
      unique.add(item);
    }
    return unique;
  }
}
