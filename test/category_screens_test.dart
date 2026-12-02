import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/screens/category_spending_screen.dart';
import 'package:lumina_finances/theme/app_theme.dart';
import 'package:lumina_finances/utils/money.dart';

import 'helpers/seed.dart';

const _e = 'k@teste.dev';

Future<TransactionModel> _modelo(WidgetTester tester) async {
  late TransactionModel m;
  final hoje = DateTime.now();
  String d(int dia) => DateTime(hoje.year, hoje.month, dia)
      .toIso8601String()
      .substring(0, 10);
  Map<String, Object?> tx(int id, String data, num v, String cat, String t) => {
        'id': id, 'title': t, 'amount': v, 'date': data, 'category': cat,
        'type': 'expense', 'isRecurring': 0, 'recurrenceFrequency': 'monthly',
        'description': '',
      };
  await tester.runAsync(() async {
    await seedLegacyPrefs({
      'users': jsonEncode([
        {'name': 'K', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
      ]),
      'loggedUserEmail': _e,
      'transactions_$_e': [
        jsonEncode(tx(1, d(1), 100, 'Alimentação', 'Mercado')),
        jsonEncode(tx(2, d(1), 39.9, 'Lazer', 'Netflix')),
      ],
    });
    m = TransactionModel();
    await m.loadTransactions();
  });
  return m;
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('gastos por categoria abre o detalhe e troca a categoria',
      (tester) async {
    final m = await _modelo(tester);
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: m,
      child: MaterialApp(
          theme: AppTheme.light(), home: const CategorySpendingScreen()),
    ));
    await tester.pumpAndSettle();

    expect(find.text(brl.format(139.9)), findsOneWidget); // total
    expect(find.text('Alimentação'), findsOneWidget);
    expect(find.text('Lazer'), findsOneWidget);

    await tester.tap(find.text('Lazer'));
    await tester.pumpAndSettle();
    expect(find.text('Netflix'), findsOneWidget);

    // detalhe do lançamento → chip da categoria → escolher outra
    await tester.tap(find.text('Netflix'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'Lazer'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Outros'));
    for (var i = 0; i < 10 && find.text('Categoria alterada para Outros').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(m.transactions.firstWhere((t) => t.id == 2).category, 'Outros');
    expect(find.text('Categoria alterada para Outros'), findsOneWidget);
    // saiu da lista de Lazer
    expect(find.text('Netflix'), findsNothing);

    await tester.tap(find.text('Desfazer'));
    await tester.pump();
    for (var i = 0; i < 10 && m.transactions.firstWhere((t) => t.id == 2).category != 'Lazer'; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(m.transactions.firstWhere((t) => t.id == 2).category, 'Lazer');
  });
}
