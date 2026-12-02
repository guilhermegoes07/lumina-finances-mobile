import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/models/bank_account.dart';
import 'package:lumina_finances/models/bank_account_model.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/recurrence_service.dart';

import 'helpers/seed.dart';

const _e = 'r@teste.dev';

Map<String, dynamic> _old(int id, String date, num v,
        {String type = 'expense', int rec = 0, String title = 'Aluguel'}) =>
    {
      'id': id,
      'title': title,
      'amount': v,
      'date': date,
      'category': 'Moradia',
      'type': type,
      'isRecurring': rec,
      'recurrenceFrequency': 'monthly',
      'description': '',
    };

Future<TransactionModel> _abrir(List<Map<String, dynamic>> txs) async {
  await seedLegacyPrefs({
    'users': jsonEncode([
      {'name': 'R', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
    ]),
    'loggedUserEmail': _e,
    'transactions_$_e': txs.map(jsonEncode).toList(),
  });
  final m = TransactionModel();
  await m.loadTransactions();
  return m;
}

void main() {
  group('primeira abertura depois da atualização', () {
    test('recorrentes antigos não geram lançamentos retroativos', () async {
      final hoje = DateTime.now();
      // O dia varia um pouco de mês a mês (2 a 4).
      String mes(int k) {
        final d = DateTime(hoje.year, hoje.month - k, 2 + k % 3);
        return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
            '${d.day.toString().padLeft(2, '0')}';
      }

      // Usuário marcava "recorrente" em cada aluguel digitado à mão.
      final m = await _abrir([
        for (var k = 6; k >= 1; k--) _old(7 - k, mes(k), 1500, rec: 1),
      ]);
      final antes = m.balance;
      expect(await m.runRecurrence(), 0);
      expect(m.transactions, hasLength(6));
      expect(m.balance, antes);
      // Reabrir: continua sem gerar nada retroativo.
      final r = TransactionModel();
      await r.loadTransactions();
      expect(await r.runRecurrence(), 0);
    });

    test('vários lançamentos da mesma série projetam uma série só', () {
      final hoje = DateTime(2026, 12, 2);
      final txs = [
        for (var m = 6; m <= 11; m++)
          Transaction(
              id: m,
              title: 'Aluguel',
              amount: 1500,
              date: DateTime(2026, m, 5),
              category: 'Moradia',
              type: 'expense',
              isRecurring: true),
      ];
      final proj = RecurrenceService.project(txs, today: hoje, months: 1);
      // dez/2026 e jan/2027, uma vez cada
      expect(proj.map((t) => t.date),
          [DateTime(2026, 12, 5), DateTime(2027, 1, 5)]);
    });
  });

  group('conta', () {
    test('saldo numa data anterior à data do saldo informado', () {
      final conta = BankAccount(
          id: 'c',
          name: 'Nu',
          bankName: 'Nubank',
          accountType: 'Conta Corrente',
          balance: 1000,
          balanceDate: DateTime(2026, 12, 2));
      final txs = [
        Transaction(
            title: 'x',
            amount: 200,
            date: DateTime(2026, 12, 1),
            category: 'Outros',
            type: 'expense',
            accountId: 'c'),
      ];
      // No fim de 30/11 havia 1.200 (o −200 de 01/12 ainda não tinha saído).
      expect(
          BankAccountModel.balanceOf(conta, txs,
              today: DateTime(2026, 12, 2), at: DateTime(2026, 11, 30)),
          1200);
    });
  });

  group('importação', () {
    test('dois gastos iguais no mesmo extrato entram os dois', () async {
      final m = await _abrir([]);
      Transaction cafe() => Transaction(
          title: 'Padaria',
          amount: 8.5,
          date: DateTime(2026, 11, 3),
          category: 'Alimentação',
          type: 'expense',
          source: 'import');
      expect(await m.addTransactions([cafe(), cafe()], importBatchId: 'L'), 2);
      // reimportar o mesmo lote: os dois já existem
      expect(await m.addTransactions([cafe(), cafe()], importBatchId: 'L2'), 0);
    });
  });

  test('ids repetidos de versões antigas são renumerados na leitura', () async {
    final m = await _abrir([
      _old(1, '2026-11-01', 10),
      _old(1, '2026-11-02', 20),
    ]);
    expect(m.transactions.map((t) => t.id).toSet(), hasLength(2));
    await m.deleteTransaction(m.transactions.first.id!);
    expect(m.transactions, hasLength(1));
  });
}
