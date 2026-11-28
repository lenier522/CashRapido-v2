import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:cashrapido/models/models.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cashrapido_hive_test_');
    Hive.init(tempDir.path);
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(InternalTransactionAdapter());
    }
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('el adaptador conserva la foto del recibo', () async {
    Box<InternalTransaction> box = await Hive.openBox<InternalTransaction>(
      'transactions_receipt',
    );
    await box.add(
      InternalTransaction(
        id: 'tx-1',
        amount: -12.5,
        currency: 'USD',
        categoryId: 'cat_food',
        date: DateTime.utc(2026, 11, 16),
        title: 'Almuerzo',
        cardId: 'card-1',
        receiptImageFileName: 'receipt_test.jpg',
      ),
    );
    await box.close();

    box = await Hive.openBox<InternalTransaction>('transactions_receipt');
    expect(box.values.single.receiptImageFileName, 'receipt_test.jpg');
  });

  test('el adaptador sigue leyendo movimientos sin recibo', () async {
    Box<InternalTransaction> box = await Hive.openBox<InternalTransaction>(
      'transactions_without_receipt',
    );
    await box.add(
      InternalTransaction(
        id: 'tx-2',
        amount: 20,
        currency: 'CUP',
        categoryId: 'cat_salary',
        date: DateTime.utc(2026, 11, 16),
        title: 'Salario',
      ),
    );
    await box.close();

    box = await Hive.openBox<InternalTransaction>(
      'transactions_without_receipt',
    );
    expect(box.values.single.receiptImageFileName, isNull);
  });
}
