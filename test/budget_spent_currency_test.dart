import 'dart:io';

import 'package:cashrapido/models/currency_conversion.dart';
import 'package:cashrapido/models/models.dart';
import 'package:cashrapido/models/net_worth_snapshot.dart';
import 'package:cashrapido/models/notification_item.dart';
import 'package:cashrapido/models/recurring_transaction.dart';
import 'package:cashrapido/models/saving_goal.dart';
import 'package:cashrapido/providers/app_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('budget_spent_currency_test');
    Hive.init(tempDir.path);

    void register<T>(TypeAdapter<T> adapter) {
      if (!Hive.isAdapterRegistered(adapter.typeId)) {
        Hive.registerAdapter(adapter);
      }
    }

    register(CategoryAdapter());
    register(InternalTransactionAdapter());
    register(AccountCardAdapter());
    register(RecurringTransactionAdapter());
    register(NotificationItemAdapter());
    register(SavingGoalAdapter());
    register(NetWorthSnapshotAdapter());
  });

  tearDown(() async {
    await Hive.close();
    await Hive.deleteFromDisk();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('gasto por categoría convierte monedas a la moneda principal', () async {
    final provider = AppProvider();
    await provider.init();

    await provider.replaceCurrencyConversions(const <CurrencyConversion>[
      CurrencyConversion(fromCode: 'USD', toCode: 'CUP', rate: 320),
    ]);

    const categoryId = 'cat_food';
    // No hay tarjetas por defecto: crea una en CUP.
    await provider.addCard(
      AccountCard(
        id: 'card_cup',
        name: 'CUP',
        balance: 1000,
        currency: 'CUP',
        cardNumber: '0000',
        expiryDate: '12/30',
        colorValue: 0xFF111111,
      ),
    );
    final cardCup = 'card_cup';

    await provider.addCard(
      AccountCard(
        id: 'card_usd',
        name: 'USD',
        balance: 100,
        currency: 'USD',
        cardNumber: '0000',
        expiryDate: '12/30',
        colorValue: 0xFF000000,
      ),
    );

    final now = DateTime.now();
    final e1 = await provider.addTransaction(
      amount: -100,
      title: 'CUP',
      categoryId: categoryId,
      currency: 'CUP',
      cardId: cardCup,
      date: now,
    );
    final e2 = await provider.addTransaction(
      amount: -2,
      title: 'USD',
      categoryId: categoryId,
      currency: 'USD',
      cardId: 'card_usd',
      date: now,
    );

    expect(e1, isNull);
    expect(e2, isNull);
    // 100 CUP + 2 USD * 320 = 740 CUP (no 102)
    expect(provider.getSpentForCategoryThisMonth(categoryId), closeTo(740, 0.001));
  });
}
