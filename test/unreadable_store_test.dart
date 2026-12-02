import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/seed.dart';

const _e = 'u@teste.dev';

void main() {
  setUp(() => seedLegacyPrefs({
        'users': jsonEncode([
          {'name': 'U', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
        ]),
        'loggedUserEmail': _e,
        'transactions_$_e': [
          jsonEncode(Transaction(
                  id: 1,
                  title: 'x',
                  amount: 1,
                  date: DateTime(2026, 1, 1),
                  category: 'Outros',
                  type: 'expense')
              .toMap())
        ],
        'goals_$_e': ['{"id":"g1","name":"Viagem","targetAmount":100,"currentAmount":0,"deadline":"2027-01-01T00:00:00.000","category":"Viagem","description":""}'],
      }));

  Future<String> corromper(String chave) async {
    final p = await SharedPreferences.getInstance();
    const lixo = 'AQIDBAUGBwgJCgsMDQ4PEBESExQVFhcYGRobHB0eHyA=';
    await p.setString('enc.$chave', lixo);
    return lixo;
  }

  test('lançamentos ilegíveis não são sobrescritos por uma inclusão', () async {
    final lixo = await corromper('transactions_$_e');
    final m = TransactionModel();
    await m.loadTransactions();
    expect(m.readFailed, isTrue);
    await m.addTransaction(Transaction(
        title: 'novo', amount: 2, date: DateTime(2026, 2, 1),
        category: 'Outros', type: 'expense'));
    final p = await SharedPreferences.getInstance();
    expect(p.getString('enc.transactions_$_e'), lixo);
  });

  test('metas ilegíveis não são sobrescritas por uma inclusão', () async {
    final lixo = await corromper('goals_$_e');
    final m = FinancialGoalModel();
    await m.loadGoals();
    await expectLater(
        m.addGoal(FinancialGoal(
            name: 'Nova', targetAmount: 10, deadline: DateTime(2027))),
        throwsA(anything));
    final p = await SharedPreferences.getInstance();
    expect(p.getString('enc.goals_$_e'), lixo);
  });
}
