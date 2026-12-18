import 'package:cashrapido/models/models.dart';
import 'package:cashrapido/services/stats_aggregator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('totals convierte importes antes de sumar cuando se pasa amountOf', () {
    final now = DateTime(2026, 12, 1);
    final txs = <InternalTransaction>[
      InternalTransaction(
        id: '1',
        amount: -100,
        currency: 'CUP',
        categoryId: 'food',
        date: now,
        title: 'a',
      ),
      InternalTransaction(
        id: '2',
        amount: -2,
        currency: 'USD',
        categoryId: 'food',
        date: now,
        title: 'b',
      ),
      InternalTransaction(
        id: '3',
        amount: 1,
        currency: 'USD',
        categoryId: 'salary',
        date: now,
        title: 'c',
      ),
    ];

    final totals = StatsAggregator.totals(
      txs,
      amountOf: (t) => t.currency == 'USD' ? t.amount * 320 : t.amount,
    );

    expect(totals.expense, closeTo(740, 0.001));
    expect(totals.income, closeTo(320, 0.001));
    expect(totals.byCategory['food'], closeTo(740, 0.001));
    expect(totals.byCategory['salary'], closeTo(320, 0.001));
  });
}
