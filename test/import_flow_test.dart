import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/finance/import_history.dart';
import 'package:lumina_finances/import/import_service.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/screens/import/review_screen.dart';
import 'package:lumina_finances/theme/app_theme.dart';

import 'helpers/seed.dart';

const _e = 'i@teste.dev';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('OFX: revisa, importa, reimportar não duplica, desfazer apaga',
      (tester) async {
    late TransactionModel model;
    late ReviewHooks hooks;
    final service = ImportService();
    await tester.runAsync(() async {
      await seedLegacyPrefs({
        'users': jsonEncode([
          {'name': 'I', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
        ]),
        'loggedUserEmail': _e,
      });
      model = TransactionModel();
      await model.loadTransactions();
      hooks = await ImportService.reviewHooks();
    });
    final s = (await tester.runAsync(
        () => service.parseFile('test/import/fixtures/ofx1_conta.ofx')))!;
    expect(s.entries, hasLength(3));
    expect(s.entries.every((e) => e.externalId != null), isTrue);

    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    Future<void> revisarEImportar() async {
      await tester.pumpWidget(ChangeNotifierProvider.value(
        value: model,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                    ctx,
                    MaterialPageRoute(
                        builder: (_) => ImportReviewScreen(
                            statement: s, label: 'extrato.ofx', hooks: hooks))),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
      await tester.pumpAndSettle();
      final botao = find.textContaining('Importar ');
      expect(botao, findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(botao);
        await Future.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
    }

    await revisarEImportar();
    expect(model.transactions, hasLength(3));
    expect(model.transactions.every((t) => t.source == 'import'), isTrue);

    // Segunda vez: todas marcadas como já existentes (desmarcadas).
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: model,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: ImportReviewScreen(statement: s, label: 'extrato.ofx', hooks: hooks),
      ),
    ));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('Importar 0 · 3 duplicadas ignoradas'), findsOneWidget);

    final lotes = (await tester.runAsync(ImportHistory.load))!;
    expect(lotes.single.count, 3);
    expect(await tester.runAsync(() => model.deleteBatch(lotes.single.id)), 3);
    expect(model.transactions, isEmpty);
  });
}
