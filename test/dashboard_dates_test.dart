import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/investment.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/models/user_profile.dart';
import 'package:lumina_finances/screens/dashboard_screen.dart';
import 'package:lumina_finances/theme/app_theme.dart';
import 'package:lumina_finances/utils/money.dart';

import 'helpers/seed.dart';

const _e = 'd@teste.dev';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('agendado não entra no saldo, aparece em Próximos e no mês futuro',
      (tester) async {
    final hoje = DateTime.now();
    final passado = DateTime(hoje.year, hoje.month - 1, 1);
    final futuro = DateTime(hoje.year, hoje.month, hoje.day + 30);
    Map<String, Object?> tx(int id, DateTime d, double v, String type,
            String title) =>
        Transaction(
                id: id,
                title: title,
                amount: v,
                date: d,
                category: 'Outros',
                type: type)
            .toMap();

    late TransactionModel model;
    await tester.runAsync(() async {
      await seedLegacyPrefs({
        'users': jsonEncode([
          {'name': 'D', 'email': _e, 'passwordHash': '', 'profileType': 'Pessoal'}
        ]),
        'loggedUserEmail': _e,
        'transactions_$_e': [
          jsonEncode(tx(1, passado, 1000, 'income', 'Salário')),
          jsonEncode(tx(2, futuro, 300, 'expense', 'IPVA')),
        ],
      });
      model = TransactionModel();
      await model.loadTransactions();
    });
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => UserProfile(name: 'D')),
        ChangeNotifierProvider.value(value: model),
        ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
        ChangeNotifierProvider(create: (_) => InvestmentModel()),
      ],
      child: MaterialApp(theme: AppTheme.light(), home: const DashboardScreen()),
    ));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    // Saldo de hoje (texto exato do card): o agendado não foi descontado.
    expect(find.text(brl.format(1000)), findsWidgets);
    expect(find.text(brl.format(700)), findsNothing);
    expect(find.text('Próximos'), findsOneWidget);
    expect(find.text('IPVA'), findsOneWidget);
    expect(find.text('Agendado'), findsOneWidget);

    // Navega até o mês do agendado: o resultado do mês mostra o valor.
    final alvo = DateTime(futuro.year, futuro.month);
    var m = DateTime(hoje.year, hoje.month);
    while (m.isBefore(alvo)) {
      await tester.tap(find.byTooltip('Próximo mês'));
      await tester.pumpAndSettle();
      m = DateTime(m.year, m.month + 1);
    }
    expect(find.textContaining('agendado'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
