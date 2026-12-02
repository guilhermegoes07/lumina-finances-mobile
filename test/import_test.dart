import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/services/export_import_service.dart';

const _email = 'a@teste.dev';

String _arquivo(List<Map<String, dynamic>> txs) =>
    jsonEncode({'app': 'Lumina Finances', 'transactions': txs});

Map<String, dynamic> _t(String date, num amount,
        {String type = 'expense', String title = 'x'}) =>
    {
      'title': title,
      'amount': amount,
      'date': date,
      'category': 'Outros',
      'type': type,
    };

void main() {
  test('ignora itens inválidos e conta quantos', () {
    final r = ExportImportService.parseTransactionsJson(_arquivo([
      _t('2026-11-01', 10),
      _t('2026-13-45', 10), // data inválida
      _t('2026-11-02', -5), // negativo
      _t('2026-11-03', 10, type: 'hack'), // tipo inválido
      {'title': 'sem valor', 'date': '2026-11-04', 'type': 'income'},
    ]));
    expect(r.transactions, hasLength(1));
    expect(r.skipped, 4);
  });

  test('arquivo de outro app é recusado', () {
    expect(
      () => ExportImportService.parseTransactionsJson(
          jsonEncode({'app': 'Outro', 'transactions': []})),
      throwsFormatException,
    );
  });

  test('reimportar o mesmo arquivo não duplica', () async {
    SharedPreferences.setMockInitialValues({
      'users': jsonEncode([
        {'name': 'A', 'email': _email, 'passwordHash': '', 'profileType': 'Pessoal'}
      ]),
      'loggedUserEmail': _email,
    });
    final model = TransactionModel();
    await model.loadTransactions();
    final r = ExportImportService.parseTransactionsJson(_arquivo([
      _t('2026-11-01', 10),
      _t('2026-11-02', 20, type: 'income'),
    ]));

    expect(await model.addTransactions(r.transactions), 2);
    expect(await model.addTransactions(r.transactions), 0);
    expect(model.transactions, hasLength(2));
    expect(model.transactions.map((t) => t.id).toSet(), hasLength(2));
  });
}
