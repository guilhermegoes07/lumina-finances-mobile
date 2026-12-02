import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/investment.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/auth_service.dart';

import '../helpers/seed.dart';

const _a = 'a@teste.dev';

void main() {
  test('load que termina depois do logout não repõe os dados do usuário A',
      () async {
    await seedLegacyPrefs({
      'users': jsonEncode([
        {'name': 'A', 'email': _a, 'passwordHash': '', 'profileType': 'Pessoal'}
      ]),
      'transactions_$_a': [
        jsonEncode(Transaction(
                id: 1,
                title: 'x',
                amount: 1,
                date: DateTime(2026, 1, 1),
                category: 'Outros',
                type: 'expense')
            .toMap())
      ],
      'goals_$_a': [jsonEncode(FinancialGoal(name: 'g', targetAmount: 1).toJson())],
    });
    // Começa deslogado: models vazios.
    final tx = TransactionModel();
    final goals = FinancialGoalModel();
    final inv = InvestmentModel();
    await Future.wait(
        [tx.loadTransactions(), goals.loadGoals(), inv.loadUserInvestments()]);
    expect(tx.transactions, isEmpty);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('loggedUserEmail', _a);
    final pending = [tx.loadTransactions(), goals.loadGoals()];
    // A sessão muda (logout) enquanto a leitura ainda está em andamento.
    AuthService.sessionEpoch.value++;
    await Future.wait(pending);

    expect(tx.transactions, isEmpty);
    expect(goals.goals, isEmpty);

    // Na sessão atual, o load normal funciona.
    await tx.loadTransactions();
    expect(tx.transactions, hasLength(1));
  });
}
