import 'package:cashrapido/models/business_expense.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BusinessExpense buildExpense({String? receiptImageFileName}) {
    return BusinessExpense(
      id: 'expense-1',
      businessId: 'biz-1',
      amount: 120.5,
      category: 'Insumos',
      description: 'Compra de azúcar',
      currency: 'CUP',
      date: DateTime.utc(2026, 11, 16),
      receiptImageFileName: receiptImageFileName,
    );
  }

  test('copyWith conserva la foto del recibo si no se indica nada', () {
    final BusinessExpense expense = buildExpense(
      receiptImageFileName: 'receipt_123.jpg',
    );

    final BusinessExpense updated = expense.copyWith(amount: 150);

    expect(updated.amount, 150);
    expect(updated.receiptImageFileName, 'receipt_123.jpg');
  });

  test('copyWith permite quitar la foto del recibo', () {
    final BusinessExpense expense = buildExpense(
      receiptImageFileName: 'receipt_123.jpg',
    );

    final BusinessExpense updated = expense.copyWith(
      receiptImageFileName: null,
    );

    expect(updated.receiptImageFileName, isNull);
  });
}
