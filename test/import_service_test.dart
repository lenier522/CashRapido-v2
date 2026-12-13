import 'package:cashrapido/models/models.dart';
import 'package:cashrapido/services/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

InternalTransaction _transaction({
  required double amount,
  required DateTime date,
  required String title,
  String currency = 'CUP',
}) {
  return InternalTransaction(
    id: 'tx-${date.millisecondsSinceEpoch}-$amount',
    amount: amount,
    currency: currency,
    categoryId: 'cat-1',
    date: date,
    title: title,
  );
}

Category _category(String id, String name) {
  return Category(
    id: id,
    name: name,
    iconCode: 0xe000,
    colorValue: 0xFF18C96E,
  );
}

void main() {
  const ImportService service = ImportService();

  group('ImportService.parseCsv', () {
    test('lee un CSV con encabezado y moneda por fila', () {
      const String csv =
          'Fecha,Descripción,Importe,Moneda\n'
          '2026-01-15,Café,-12.50,USD\n'
          '2026-01-16,Nómina,1500,CUP\n';

      final ImportParseResult result = service.parseCsv(csv);

      expect(result.format, 'csv');
      expect(result.transactions, hasLength(2));
      expect(result.skippedLines, 0);

      final ImportedTransaction cafe = result.transactions.first;
      expect(cafe.date, DateTime(2026, 1, 15));
      expect(cafe.description, 'Café');
      expect(cafe.amount, -12.5);
      expect(cafe.currency, 'USD');
      expect(cafe.isExpense, isTrue);
      expect(cafe.absoluteAmount, 12.5);
    });

    test('admite punto y coma como delimitador', () {
      const String csv =
          'fecha;concepto;importe\n'
          '15/01/2026;Supermercado;-45,20\n';

      final ImportParseResult result = service.parseCsv(csv);

      expect(result.transactions, hasLength(1));
      expect(result.transactions.first.amount, -45.2);
      expect(result.transactions.first.date, DateTime(2026, 1, 15));
    });

    test('reconoce encabezados en inglés', () {
      const String csv =
          'Date,Description,Amount,Currency\n'
          '2026-02-03,Coffee shop,-3.75,EUR\n';

      final ImportParseResult result = service.parseCsv(csv);

      expect(result.transactions, hasLength(1));
      expect(result.transactions.first.currency, 'EUR');
      expect(result.transactions.first.description, 'Coffee shop');
    });

    test('sin encabezado adivina fecha, descripción e importe', () {
      const String csv = '2026-03-01,Panadería,-5.00\n';

      final ImportedTransaction item = service.parseCsv(csv).transactions.single;

      expect(item.description, 'Panadería');
      expect(item.amount, -5);
    });

    test('sin encabezado detecta el importe en la segunda columna', () {
      const String csv = '2026-03-02,-12.00,Farmacia\n';

      final ImportedTransaction item = service.parseCsv(csv).transactions.single;

      expect(item.description, 'Farmacia');
      expect(item.amount, -12);
    });

    test('respeta comas dentro de campos entre comillas', () {
      const String csv =
          'fecha,descripcion,importe\n'
          '2026-04-01,"Compra, grande",-100.00\n';

      final ImportedTransaction item = service.parseCsv(csv).transactions.single;

      expect(item.description, 'Compra, grande');
    });

    test('cuenta las líneas que no se pueden interpretar', () {
      const String csv =
          'fecha,descripcion,importe\n'
          'no-es-fecha,Roto,-10\n'
          '2026-05-01,Válido,-20\n';

      final ImportParseResult result = service.parseCsv(csv);

      expect(result.transactions, hasLength(1));
      expect(result.skippedLines, 1);
    });

    test('ignora importes a cero', () {
      const String csv = '2026-05-02,Neutro,0\n';

      final ImportParseResult result = service.parseCsv(csv);

      expect(result.transactions, isEmpty);
      expect(result.skippedLines, 1);
    });

    test('devuelve un resultado vacío con contenido vacío', () {
      final ImportParseResult result = service.parseCsv('   \n\n');
      expect(result.transactions, isEmpty);
      expect(result.skippedLines, 0);
    });
  });

  group('ImportService importes', () {
    ImportedTransaction parseAmount(String raw) {
      // Se usa punto y coma para que una coma decimal no se confunda con el
      // delimitador de columnas.
      final ImportParseResult result = service.parseCsv(
        'fecha;descripcion;importe\n2026-01-01;Prueba;$raw\n',
      );
      expect(result.transactions, hasLength(1), reason: 'importe: $raw');
      return result.transactions.single;
    }

    test('interpreta paréntesis como negativo', () {
      expect(parseAmount('(12.50)').amount, -12.5);
    });

    test('interpreta formato europeo 1.234,56', () {
      expect(parseAmount('1.234,56').amount, closeTo(1234.56, 0.0001));
    });

    test('interpreta formato anglosajón 1,234.56', () {
      expect(parseAmount('1,234.56').amount, closeTo(1234.56, 0.0001));
    });

    test('limpia símbolos de moneda', () {
      expect(parseAmount(r'$ -99.90').amount, -99.9);
      expect(parseAmount('€ 15,00').amount, 15);
    });

    test('interpreta coma decimal simple', () {
      expect(parseAmount('-12,50').amount, -12.5);
    });
  });

  group('ImportService fechas', () {
    DateTime? parseDate(String raw) {
      final ImportParseResult result = service.parseCsv(
        'fecha,descripcion,importe\n$raw,Prueba,-1\n',
      );
      return result.transactions.isEmpty
          ? null
          : result.transactions.single.date;
    }

    test('lee ISO con hora', () {
      expect(parseDate('2024-01-31T10:00:00'), DateTime(2024, 1, 31));
    });

    test('usa el día cuando supera 12', () {
      expect(parseDate('15/01/2026'), DateTime(2026, 1, 15));
    });

    test('interpreta día/mes cuando ambos son ambiguos', () {
      expect(parseDate('05/06/2026'), DateTime(2026, 6, 5));
    });

    test('lee el formato compacto yyyyMMdd', () {
      expect(parseDate('20260115'), DateTime(2026, 1, 15));
    });

    test('rechaza fechas imposibles como 31/02', () {
      expect(parseDate('31/02/2026'), isNull);
    });
  });

  group('ImportService.parseOfx', () {
    const String ofx = '''
OFXHEADER:100
<OFX>
<CURDEF>USD
<BANKTRANLIST>
<STMTTRN>
<TRNTYPE>DEBIT
<DTPOSTED>20260115
<TRNAMT>-25.00
<NAME>Supermercado
</STMTTRN>
<STMTTRN>
<TRNTYPE>CREDIT
<DTPOSTED>20260116
<TRNAMT>1500.00
<MEMO>Pago cliente
</STMTTRN>
</BANKTRANLIST>
</OFX>
''';

    test('lee bloques STMTTRN, importes, fechas y moneda', () {
      final ImportParseResult result = service.parseOfx(ofx);

      expect(result.format, 'ofx');
      expect(result.transactions, hasLength(2));

      final ImportedTransaction first = result.transactions.first;
      expect(first.date, DateTime(2026, 1, 15));
      expect(first.amount, -25);
      expect(first.description, 'Supermercado');
      expect(first.currency, 'USD');

      final ImportedTransaction second = result.transactions.last;
      expect(second.amount, 1500);
      expect(second.description, 'Pago cliente');
      expect(second.isExpense, isFalse);
    });

    test('detecta el formato OFX por la extensión del archivo', () {
      final ImportParseResult result = service.parse(
        ofx,
        fileName: 'extracto.qfx',
      );
      expect(result.format, 'ofx');
    });

    test('detecta el formato OFX por el contenido', () {
      final ImportParseResult result = service.parse(ofx);
      expect(result.format, 'ofx');
    });

    test('omite bloques sin importe o sin fecha válida', () {
      const String broken = '''
<OFX>
<STMTTRN>
<DTPOSTED>20260115
<NAME>Sin importe
</STMTTRN>
<STMTTRN>
<TRNAMT>-10
<NAME>Sin fecha
</STMTTRN>
</OFX>
''';

      final ImportParseResult result = service.parseOfx(broken);

      expect(result.transactions, isEmpty);
      expect(result.skippedLines, 2);
    });
  });

  group('ImportService.suggestCategoryId', () {
    final List<Category> categories = <Category>[
      _category('food', 'Comida'),
      _category('transport', 'Transporte'),
      _category('salary', 'Salario'),
      _category('other', 'Otros'),
    ];

    test('devuelve null sin categorías', () {
      expect(service.suggestCategoryId('Supermercado', const []), isNull);
    });

    test('coincide con el nombre de la categoría del usuario', () {
      expect(
        service.suggestCategoryId('Pago de comida rápida', categories),
        'food',
      );
    });

    test('usa el diccionario de palabras clave', () {
      expect(service.suggestCategoryId('Taxi al centro', categories), 'transport');
      expect(service.suggestCategoryId('Nómina mensual', categories), 'salary');
    });

    test('devuelve null cuando nada coincide', () {
      expect(
        service.suggestCategoryId('Movimiento desconocido XYZ', categories),
        isNull,
      );
    });
  });

  group('ImportService duplicados', () {
    test('la huella ignora mayúsculas y espacios extra', () {
      final String a = ImportService.fingerprint(
        DateTime(2026, 1, 15),
        -12.5,
        'Café  Central',
      );
      final String b = ImportService.fingerprint(
        DateTime(2026, 1, 15),
        -12.5,
        ' café central ',
      );
      expect(a, b);
    });

    test('filtra movimientos ya registrados', () {
      final List<InternalTransaction> existing = <InternalTransaction>[
        _transaction(
          amount: -12.5,
          date: DateTime(2026, 1, 15),
          title: 'Café',
        ),
      ];
      final List<ImportedTransaction> incoming = <ImportedTransaction>[
        ImportedTransaction(
          date: DateTime(2026, 1, 15),
          description: 'Café',
          amount: -12.5,
          currency: 'CUP',
        ),
        ImportedTransaction(
          date: DateTime(2026, 1, 16),
          description: 'Pan',
          amount: -2,
          currency: 'CUP',
        ),
      ];

      final List<ImportedTransaction> unique = service.filterDuplicates(
        incoming,
        existing,
      );

      expect(unique, hasLength(1));
      expect(unique.single.description, 'Pan');
    });

    test('también elimina duplicados internos del archivo', () {
      final List<ImportedTransaction> incoming = <ImportedTransaction>[
        ImportedTransaction(
          date: DateTime(2026, 1, 15),
          description: 'Café',
          amount: -12.5,
          currency: 'CUP',
        ),
        ImportedTransaction(
          date: DateTime(2026, 1, 15),
          description: 'Café',
          amount: -12.5,
          currency: 'CUP',
        ),
      ];

      final List<ImportedTransaction> unique = service.filterDuplicates(
        incoming,
        const <InternalTransaction>[],
      );

      expect(unique, hasLength(1));
    });
  });
}
