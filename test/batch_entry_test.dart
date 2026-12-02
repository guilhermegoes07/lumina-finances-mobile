import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/finance/import_history.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/screens/import/batch_entry_screen.dart';
import 'package:lumina_finances/theme/app_theme.dart';

import 'helpers/seed.dart';

const _e = 'l@teste.dev';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('lote: data repete, dois iguais entram, desfazer apaga o lote',
      (tester) async {
    late TransactionModel model;
    await tester.runAsync(() async {
      await seedLegacyPrefs({
        'users': jsonEncode([
          {'name': 'L', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
        ]),
        'loggedUserEmail': _e,
      });
      model = TransactionModel();
      await model.loadTransactions();
    });
    tester.view.physicalSize = const Size(1200, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: model,
      child: MaterialApp(theme: AppTheme.light(), home: const BatchEntryScreen()),
    ));
    await tester.pumpAndSettle();

    Future<void> preencher(int linha, String desc, String valor) async {
      await tester.enterText(find.widgetWithText(TextFormField, 'Descrição').at(linha), desc);
      await tester.enterText(find.widgetWithText(TextFormField, 'Valor').at(linha), valor);
      await tester.pump();
    }

    await tester.enterText(find.widgetWithText(TextFormField, 'Data').first, '05/03/2024');
    await preencher(0, 'Café', '7,50');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.tap(find.text('Adicionar linha'));
    await tester.pumpAndSettle();
    await preencher(1, 'Café', '7,50');
    expect(find.text('Salvar 2 lançamentos'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.text('Salvar 2 lançamentos'));
      await Future.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();

    final lote = model.transactions;
    expect(lote, hasLength(2));
    expect(lote.every((t) => t.date == DateTime(2024, 3, 5)), isTrue);
    final batches = await tester.runAsync(ImportHistory.load);
    expect(batches!.single.count, 2);
    expect(await tester.runAsync(() => model.deleteBatch(batches.single.id)), 2);
    expect(model.transactions, isEmpty);
  });
}
