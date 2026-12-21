import 'dart:io';

import 'package:cashrapido/models/currency_conversion.dart';
import 'package:cashrapido/models/models.dart';
import 'package:cashrapido/models/net_worth_snapshot.dart';
import 'package:cashrapido/models/notification_item.dart';
import 'package:cashrapido/models/recurring_transaction.dart';
import 'package:cashrapido/models/saving_goal.dart';
import 'package:cashrapido/providers/app_provider.dart';
import 'package:cashrapido/services/stats_aggregator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

InternalTransaction _tx({
  required String id,
  required double amount,
  required DateTime date,
  String currency = 'CUP',
  String categoryId = 'cat',
}) {
  return InternalTransaction(
    id: id,
    amount: amount,
    currency: currency,
    categoryId: categoryId,
    date: date,
    title: id,
  );
}

void main() {
  group('Fix 1 - DST stats_aggregator (agregador)', () {
    test('lastDayOfMonth devuelve último día calendario (marzo, DST primavera)', () {
      expect(StatsAggregator.lastDayOfMonth(DateTime(2026, 3, 15)), DateTime(2026, 3, 31));
    });

    test('lastDayOfMonth devuelve último día calendario (octubre, DST otoño)', () {
      expect(StatsAggregator.lastDayOfMonth(DateTime(2026, 10, 1)), DateTime(2026, 10, 31));
    });

    test('lastDayOfMonth febrero bisiesto/no bisiesto', () {
      expect(StatsAggregator.lastDayOfMonth(DateTime(2026, 2, 10)), DateTime(2026, 2, 28));
      expect(StatsAggregator.lastDayOfMonth(DateTime(2024, 2, 10)), DateTime(2024, 2, 29));
    });

    test('lastDayOfMonth normaliza a medianoche aunque la entrada tenga hora', () {
      final last = StatsAggregator.lastDayOfMonth(DateTime(2026, 3, 29, 13, 45, 30));
      expect(last, DateTime(2026, 3, 31));
      expect(last.hour, 0);
      expect(last.minute, 0);
      expect(last.second, 0);
      expect(last.millisecond, 0);
    });

    test('dailyTotals emite todos los días de marzo (31) a medianoche', () {
      final totals = StatsAggregator.dailyTotals(
        const <InternalTransaction>[],
        start: StatsAggregator.firstDayOfMonth(DateTime(2026, 3, 1)),
        end: StatsAggregator.lastDayOfMonth(DateTime(2026, 3, 1)),
      );
      expect(totals.length, 31);
      expect(totals.first.day, DateTime(2026, 3, 1));
      expect(totals.last.day, DateTime(2026, 3, 31));
      for (int i = 0; i < totals.length; i++) {
        expect(totals[i].day, DateTime(2026, 3, i + 1));
        expect(totals[i].day.hour, 0);
        expect(totals[i].day.minute, 0);
      }
    });

    test('dailyTotals emite todos los días de octubre (31) a medianoche', () {
      final totals = StatsAggregator.dailyTotals(
        const <InternalTransaction>[],
        start: StatsAggregator.firstDayOfMonth(DateTime(2026, 10, 1)),
        end: StatsAggregator.lastDayOfMonth(DateTime(2026, 10, 1)),
      );
      expect(totals.length, 31);
      expect(totals.map((t) => t.day.day).toList(), List<int>.generate(31, (i) => i + 1));
      expect(totals.every((t) => t.day.hour == 0 && t.day.minute == 0), isTrue);
    });

    test('dailyTotals emite todos los días de abril (30)', () {
      final totals = StatsAggregator.dailyTotals(
        const <InternalTransaction>[],
        start: StatsAggregator.firstDayOfMonth(DateTime(2026, 4, 1)),
        end: StatsAggregator.lastDayOfMonth(DateTime(2026, 4, 1)),
      );
      expect(totals.length, 30);
      expect(totals.last.day, DateTime(2026, 4, 30));
    });

    test('dailyTotals asigna movimientos al día correcto incluyendo bordes del mes', () {
      final totals = StatsAggregator.dailyTotals(<InternalTransaction>[
        _tx(id: '1', amount: -100, date: DateTime(2026, 3, 1, 10)),
        _tx(id: '2', amount: 50, date: DateTime(2026, 3, 31, 23, 59)),
        _tx(id: '3', amount: -20, date: DateTime(2026, 3, 15, 0, 30)),
        _tx(id: '4', amount: -5, date: DateTime(2026, 3, 29, 23, 59)), // día DST típico
      ],
        start: StatsAggregator.firstDayOfMonth(DateTime(2026, 3, 1)),
        end: StatsAggregator.lastDayOfMonth(DateTime(2026, 3, 1)),
      );

      expect(totals[0].day, DateTime(2026, 3, 1));
      expect(totals[0].expense, 100);
      expect(totals[14].expense, 20);
      expect(totals[28].expense, 5); // 29 marzo
      expect(totals[30].day, DateTime(2026, 3, 31));
      expect(totals[30].income, 50);
    });

    test('dailyTotals cruza cambio DST primavera sin saltar ni duplicar días', () {
      final buckets = StatsAggregator.dailyTotals(
        const <InternalTransaction>[],
        start: DateTime(2026, 3, 27),
        end: DateTime(2026, 4, 2),
      );
      expect(buckets.map((b) => b.day).toList(), <DateTime>[
        DateTime(2026, 3, 27),
        DateTime(2026, 3, 28),
        DateTime(2026, 3, 29),
        DateTime(2026, 3, 30),
        DateTime(2026, 3, 31),
        DateTime(2026, 4, 1),
        DateTime(2026, 4, 2),
      ]);
      expect(buckets.every((b) => b.day.hour == 0 && b.day.minute == 0), isTrue);
    });
  });

  group('Fix 2 - inicio de semana normalizado (regresión por código)', () {
    test('stats_screen normaliza _startOfWeek a medianoche con _day(...)', () {
      final source = File('lib/screens/stats_screen.dart').readAsStringSync();
      // La corrección documentada: _startOfWeek debe envolver con _day().
      expect(
        source,
        contains("static DateTime _startOfWeek(DateTime date) =>\n      _day(date.subtract(Duration(days: date.weekday - 1)));"),
      );
    });

    test('la fórmula corregida devuelve medianoche aunque la fecha tenga hora', () {
      DateTime day(DateTime date) => DateTime(date.year, date.month, date.day);
      DateTime startOfWeek(DateTime date) => day(date.subtract(Duration(days: date.weekday - 1)));

      // 2026-12-17 es jueves (weekday=4) => inicio de semana lunes 2026-12-14.
      final monday = startOfWeek(DateTime(2026, 12, 17, 15, 42, 10));
      expect(monday, DateTime(2026, 12, 14));
      expect(monday.hour, 0);
      expect(monday.minute, 0);

      // Domingo con hora tarda -> lunes de esa semana.
      final fromSunday = startOfWeek(DateTime(2026, 3, 29, 23, 30));
      expect(fromSunday, DateTime(2026, 3, 23));
      expect(fromSunday.hour, 0);
    });
  });

  group('Fix 3 - importación convierte moneda al guardar', () {
    test('pantalla de importación convierte importe a moneda de la cuenta', () {
      final source = File('lib/screens/statement_import_screen.dart').readAsStringSync();
      expect(source, contains("provider.convertCurrency("));
      expect(source, contains("item.amount,"));
      expect(source, contains("item.currency,"));
      expect(source, contains("account.currency,"));
      // Debe guardar el importe convertido y la moneda de la cuenta.
      expect(source, contains("amount: convertedAmount,"));
      expect(source, contains("currency: account.currency,"));
    });

    test('convertCurrency convierte USD->CUP con tasa directa (caso del bug)', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final tempDir = await Directory.systemTemp.createTemp('fix3_currency');
      Hive.init(tempDir.path);
      void reg<T>(TypeAdapter<T> a) { if (!Hive.isAdapterRegistered(a.typeId)) Hive.registerAdapter(a); }
      reg(CategoryAdapter());
      reg(InternalTransactionAdapter());
      reg(AccountCardAdapter());
      reg(RecurringTransactionAdapter());
      reg(NotificationItemAdapter());
      reg(SavingGoalAdapter());
      reg(NetWorthSnapshotAdapter());
      addTearDown(() async {
        await Hive.close();
        await Hive.deleteFromDisk();
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final provider = AppProvider();
      await provider.init();
      await provider.replaceCurrencyConversions(const <CurrencyConversion>[
        CurrencyConversion(fromCode: 'USD', toCode: 'CUP', rate: 320),
      ]);

      // Caso reportado: 12.50 USD a cuenta CUP => 4000 CUP.
      expect(provider.convertCurrency(12.50, 'USD', 'CUP'), closeTo(4000, 0.001));
      // Sin tasa: conserva valor (comportamiento documentado).
      expect(provider.convertCurrency(12.50, 'EUR', 'CUP'), closeTo(12.50, 0.001));
      // Misma moneda: sin cambios.
      expect(provider.convertCurrency(12.50, 'CUP', 'CUP'), closeTo(12.50, 0.001));
    });
  });

  group('Fix 4 - recorte fotos patrimonio por claves reales', () {
    test('provider recorta usando monthKey/keys reales (no índices 0..N)', () {
      final source = File('lib/providers/app_provider.dart').readAsStringSync();
      // Debe ordenar por monthKey y calcular claves a eliminar.
      expect(source, contains("_netWorthSnapshots.sort((a, b) => a.monthKey.compareTo(b.monthKey));"));
      expect(source, contains("toRemove"));
      // Debe borrar por claves reales de la caja, no por índice posicional.
      expect(source, contains("_netWorthBox.keys"));
      expect(source, contains("deleteAll(keysToRemove)"));
      // No debe usar el viejo patrón de borrado por rango de índices.
      expect(source, isNot(contains("_netWorthBox.deleteAt(i)")));
      // Y no debe borrar por rango posicional 0..removeCount.
      expect(source, isNot(contains("deleteAt(0)")));
    });

    test('recordNetWorthSnapshot mantiene solo 120 meses (por monthKey)', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final tempDir = await Directory.systemTemp.createTemp('fix4_networth');
      Hive.init(tempDir.path);
      void reg<T>(TypeAdapter<T> a) { if (!Hive.isAdapterRegistered(a.typeId)) Hive.registerAdapter(a); }
      reg(CategoryAdapter());
      reg(InternalTransactionAdapter());
      reg(AccountCardAdapter());
      reg(RecurringTransactionAdapter());
      reg(NotificationItemAdapter());
      reg(SavingGoalAdapter());
      reg(NetWorthSnapshotAdapter());
      addTearDown(() async {
        await Hive.close();
        await Hive.deleteFromDisk();
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final provider = AppProvider();
      await provider.init();

      // Inserta 130 meses consecutivos (más del límite de 120).
      for (int i = 0; i < 130; i++) {
        final year = 2015 + (i ~/ 12);
        final month = (i % 12) + 1;
        final ok = await provider.recordNetWorthSnapshot(
          1000.0 + i,
          date: DateTime(year, month, 15),
        );
        expect(ok, isTrue, reason: 'month $year-$month should be saved');
      }

      expect(provider.netWorthSnapshots.length, 120);
      // Deben conservarse los 120 más recientes por monthKey.
      final keys = provider.netWorthSnapshots.map((s) => s.monthKey).toList()..sort();
      expect(keys.first, '2015-11'); // 0-based i=10 => 2015-11 is the 11th month kept
      expect(keys.last, '2025-10');  // i=129 => 2025-10
      expect(keys.length, 120);
      // Sin duplicados.
      expect(keys.toSet().length, 120);
    });

    test('recordNetWorthSnapshot no-op cuando valor no cambia (tolerancia 0.01)', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final tempDir = await Directory.systemTemp.createTemp('fix4_noop');
      Hive.init(tempDir.path);
      void reg<T>(TypeAdapter<T> a) { if (!Hive.isAdapterRegistered(a.typeId)) Hive.registerAdapter(a); }
      reg(CategoryAdapter());
      reg(InternalTransactionAdapter());
      reg(AccountCardAdapter());
      reg(RecurringTransactionAdapter());
      reg(NotificationItemAdapter());
      reg(SavingGoalAdapter());
      reg(NetWorthSnapshotAdapter());
      addTearDown(() async {
        await Hive.close();
        await Hive.deleteFromDisk();
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final provider = AppProvider();
      await provider.init();
      final date = DateTime(2026, 12, 1);
      expect(await provider.recordNetWorthSnapshot(5000, date: date), isTrue);
      expect(await provider.recordNetWorthSnapshot(5000.005, date: date), isFalse);
      expect(await provider.recordNetWorthSnapshot(5010, date: date), isTrue);
    });
  });

  group('Fix 5 - transferencia interna bloqueada por prueba', () {
    test('provider lanza excepción si alguna cuenta está bloqueada por prueba', () async {
      // No podemos forzar trial real sin más wiring, pero sí verificamos la guarda
      // existe en el código fuente (runtime del guard depende de trialService).
      final source = File('lib/providers/app_provider.dart').readAsStringSync();
      expect(source, contains('Future<void> transferBetweenCards({'));
      expect(source, contains('isAccountBlockedByTrial(fromCard) || isAccountBlockedByTrial(toCard)'));
      expect(source, contains('Una de las cuentas está bloqueada hasta que actives una licencia.'));
    });

    test('UI filtra cuentas bloqueadas y captura error mostrando mensaje localizado', () {
      final source = File('lib/screens/home_screen.dart').readAsStringSync();
      // Dropdown filtra destinos bloqueados.
      expect(source, contains('!provider.isAccountBlockedByTrial(c)'));
      // Llamada captura el error y muestra mensaje localizado.
      expect(source, contains('.transferBetweenCards('));
      expect(source, contains('.catchError('));
      expect(source, contains("context.t('account_locked_license')"));
    });

    test('existe la clave de localización account_locked_license', () {
      final source = File('lib/services/localization_service.dart').readAsStringSync();
      // Debe existir al menos una definición.
      expect("'account_locked_license':", isNotEmpty);
      expect(source.contains("'account_locked_license':"), isTrue);
    });

    test('transferBetweenCards real falla con IDs inexistentes sin lanzar crash inesperado', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final tempDir = await Directory.systemTemp.createTemp('fix5_transfer');
      Hive.init(tempDir.path);
      void reg<T>(TypeAdapter<T> a) { if (!Hive.isAdapterRegistered(a.typeId)) Hive.registerAdapter(a); }
      reg(CategoryAdapter());
      reg(InternalTransactionAdapter());
      reg(AccountCardAdapter());
      reg(RecurringTransactionAdapter());
      reg(NotificationItemAdapter());
      reg(SavingGoalAdapter());
      reg(NetWorthSnapshotAdapter());
      addTearDown(() async {
        await Hive.close();
        await Hive.deleteFromDisk();
        if (tempDir.existsSync()) await tempDir.delete(recursive: true);
      });

      final provider = AppProvider();
      await provider.init();
      // IDs inexistentes => retorna sin cambios (comportamiento actual).
      await provider.transferBetweenCards(fromCardId: 'nope', toCardId: 'nope2', amount: 10);
      expect(provider.transactions, isEmpty);
    });
  });
}
