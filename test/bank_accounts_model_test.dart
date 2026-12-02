import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/models/bank_account.dart';
import 'package:lumina_finances/models/bank_account_model.dart';
import 'package:lumina_finances/models/transaction.dart';

import 'helpers/seed.dart';

const _e = 'c@teste.dev';

Future<void> _seed(List<Map<String, Object?>> contas) => seedLegacyPrefs({
      'users': jsonEncode([
        {'name': 'C', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
      ]),
      'loggedUserEmail': _e,
      'bankAccounts_$_e': contas.map(jsonEncode).toList(),
    });

Transaction _t(DateTime d, double v, String? conta, {String type = 'expense'}) =>
    Transaction(
      title: 'x',
      amount: v,
      date: d,
      category: 'Outros',
      type: type,
      accountId: conta,
    );

void main() {
  test('lista vazia continua vazia (não recria contas de exemplo)', () async {
    await _seed([]);
    final m = BankAccountModel();
    await m.load();
    expect(m.accounts, isEmpty);
    await m.add(BankAccount(name: 'A', bankName: 'B', accountType: 'Conta Corrente'));
    await m.delete(m.accounts.single.id);
    final reaberto = BankAccountModel();
    await reaberto.load();
    expect(reaberto.accounts, isEmpty);
  });

  test('conta antiga ganha data do saldo e mantém o valor', () async {
    await _seed([
      {
        'id': 'n1',
        'name': 'Nubank',
        'bankName': 'Nubank',
        'accountType': 'Conta Corrente',
        'balance': 1234.5,
      }
    ]);
    final m = BankAccountModel();
    await m.load(today: DateTime(2026, 12, 2));
    final c = m.accounts.single;
    expect(c.balance, 1234.5);
    expect(c.balanceDate, DateTime(2026, 12, 2));
    final reaberto = BankAccountModel();
    await reaberto.load(today: DateTime(2026, 12, 10));
    expect(reaberto.accounts.single.balanceDate, DateTime(2026, 12, 2));
  });

  test('saldo da conta soma os lançamentos ligados desde a data do saldo',
      () {
    final conta = BankAccount(
      id: 'n1',
      name: 'Nubank',
      bankName: 'Nubank',
      accountType: 'Conta Corrente',
      balance: 1000,
      balanceDate: DateTime(2026, 11, 1),
    );
    final hoje = DateTime(2026, 12, 2);
    final txs = [
      _t(DateTime(2026, 10, 30), 999, 'n1'), // antes da data do saldo
      _t(DateTime(2026, 11, 1), 100, 'n1'),
      _t(DateTime(2026, 11, 5), 50, 'n1', type: 'income'),
      _t(DateTime(2026, 11, 6), 70, 'outra'),
      _t(DateTime(2026, 11, 7), 70, null),
      _t(DateTime(2027, 1, 7), 500, 'n1'), // agendado
    ];
    expect(BankAccountModel.balanceOf(conta, txs, today: hoje), 950);
    expect(
        BankAccountModel.balanceOf(conta, txs,
            today: hoje, at: DateTime(2027, 1, 31)),
        450);
  });
}
