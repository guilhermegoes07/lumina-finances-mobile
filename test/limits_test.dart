import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lumina_finances/models/transaction.dart';

String _tx(int id, DateTime d, double v, String cat, String type) =>
    jsonEncode(Transaction(
            id: id, title: 't', amount: v, date: d, category: cat, type: type)
        .toMap());

void main() {
  test('gasto do mês por categoria soma só saídas do mês e da categoria',
      () async {
    const e = 'a@teste.dev';
    SharedPreferences.setMockInitialValues({
      'users': jsonEncode([
        {'name': 'A', 'email': e, 'passwordHash': '', 'profileType': 'Pessoal'}
      ]),
      'loggedUserEmail': e,
      'transactions_$e': [
        _tx(1, DateTime(2026, 12, 1), 30, 'Alimentação', 'expense'),
        _tx(2, DateTime(2026, 12, 15), 20, ' alimentação ', 'expense'),
        _tx(3, DateTime(2026, 12, 2), 500, 'Alimentação', 'income'),
        _tx(4, DateTime(2026, 11, 30), 99, 'Alimentação', 'expense'),
        _tx(5, DateTime(2026, 12, 3), 7, 'Transporte', 'expense'),
      ],
    });
    final m = TransactionModel();
    await m.loadTransactions();
    expect(m.expensesByCategoryInMonth('Alimentação', DateTime(2026, 12, 20)),
        50);
  });
}
