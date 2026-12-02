import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/seed.dart';

import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/investment.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/models/user_investment.dart';
import 'package:lumina_finances/models/user_profile.dart';
import 'package:lumina_finances/screens/dashboard_screen.dart';
import 'package:lumina_finances/screens/ai_assistant_screen.dart';
import 'package:lumina_finances/services/auth_service.dart';
import 'package:lumina_finances/services/session_service.dart';

const _a = 'a@teste.dev';
const _b = 'b@teste.dev';

String _user(String email) => jsonEncode({
      'name': email,
      'email': email,
      'passwordHash': '',
      'profileType': 'Pessoal',
    });

String _tx(int id, DateTime date) => jsonEncode(Transaction(
      id: id,
      title: 't$id',
      amount: 10,
      date: date,
      category: 'Outros',
      type: 'expense',
    ).toMap());

Future<void> _settle() async {
  // Os models carregam no construtor de forma assíncrona.
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  group('Filtro por mês', () {
    test('inclui transações do dia 1 e do último dia, exclui o mês seguinte',
        () async {
      await seedLegacyPrefs({
        'users': '[${_user(_a)}]',
        'loggedUserEmail': _a,
        'transactions_$_a': [
          _tx(1, DateTime(2026, 11, 1)), // meia-noite do dia 1
          _tx(2, DateTime(2026, 11, 30, 23, 59)),
          _tx(3, DateTime(2026, 12, 1)),
          _tx(4, DateTime(2026, 10, 31, 23, 59)),
        ],
      });
      final model = TransactionModel();
      await model.loadTransactions();

      final ids = model.getTransactionsByMonth(2026, 11).map((t) => t.id);
      expect(ids, unorderedEquals([1, 2]));
    });
  });

  group('Sair da conta', () {
    test('não deixa a carteira do usuário A aparecer para o usuário B',
        () async {
      final inv = UserInvestment(
        id: 1,
        investmentName: 'CDB',
        amount: 500,
        dateInvested: DateTime(2026, 1, 1),
        yieldRate: 10,
        category: 'conservador',
        type: 'renda_fixa',
        risk: 'baixo',
        institution: 'X',
        icon: 'bank',
        color: 'blue',
      );
      await seedLegacyPrefs({
        'users': '[${_user(_a)},${_user(_b)}]',
        'loggedUserEmail': _a,
        'investments_$_a': [jsonEncode(inv.toMap())],
      });
      final transactions = TransactionModel();
      final goals = FinancialGoalModel();
      final investments = InvestmentModel();
      final profile = UserProfile(name: _a, email: _a);
      await _settle();
      expect(investments.userInvestments, hasLength(1));

      await SessionService.logout(
        transactions: transactions,
        goals: goals,
        investments: investments,
        profile: profile,
      );
      expect(await AuthService.isLoggedIn(), isFalse);
      expect(investments.userInvestments, isEmpty);

      // B entra no mesmo aparelho
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('loggedUserEmail', _b);
      await SessionService.reloadAll(
        transactions: transactions,
        goals: goals,
        investments: investments,
      );
      expect(investments.userInvestments, isEmpty);
    });
  });

  group('Perfil', () {
    test('nome e avatar editados persistem no registro lido pelo login',
        () async {
      await seedLegacyPrefs({
        'users': '[${_user(_a)}]',
        'loggedUserEmail': _a,
      });
      await AuthService.updateCurrentUser(
          name: 'Novo Nome', avatarUrl: 'https://x.dev/a.png');
      final u = await AuthService.getCurrentUser();
      expect(u!['name'], 'Novo Nome');
      expect(u['avatarUrl'], 'https://x.dev/a.png');
    });
  });

  group('Gráfico do dashboard', () {
    testWidgets('dois meses só com despesas não quebram o gráfico',
        (tester) async {
      await tester.runAsync(() => seedLegacyPrefs({
        'users': '[${_user(_a)}]',
        'loggedUserEmail': _a,
        'transactions_$_a': [
          _tx(1, DateTime(2026, 10, 5)),
          _tx(2, DateTime(2026, 11, 5)),
        ],
      }));
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => UserProfile(name: 'A')),
          ChangeNotifierProvider(create: (_) => TransactionModel()),
          ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
          ChangeNotifierProvider(create: (_) => InvestmentModel()),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LineChart), findsOneWidget);
    });
  });

  group('Assistente', () {
    testWidgets('usuário sem receitas não quebra o assistente', (tester) async {
      await tester.runAsync(() => seedLegacyPrefs({
        'users': '[${_user(_a)}]',
        'loggedUserEmail': _a,
        'transactions_$_a': [_tx(1, DateTime(2026, 11, 5))],
      }));
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // Todos os models carregam em tempo real (o armazenamento cifrado não
      // termina dentro do relógio simulado do teste).
      late TransactionModel transactions;
      late FinancialGoalModel goals;
      late InvestmentModel investments;
      await tester.runAsync(() async {
        transactions = TransactionModel();
        goals = FinancialGoalModel();
        investments = InvestmentModel();
        await transactions.loadTransactions();
        await goals.loadGoals();
        await investments.loadUserInvestments();
      });

      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => UserProfile(name: 'A')),
          ChangeNotifierProvider.value(value: transactions),
          ChangeNotifierProvider.value(value: goals),
          ChangeNotifierProvider.value(value: investments),
        ],
        child: const MaterialApp(home: AIAssistantScreen()),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('Atalhos Entradas/Saídas do dashboard', () {
    testWidgets('abrem "Adicionar Transação", não "Editar Transação"',
        (tester) async {
      // A migração usa Isolate (Argon2id): precisa de tempo real.
      await tester.runAsync(() => seedLegacyPrefs({
            'users': '[${_user(_a)}]',
            'loggedUserEmail': _a,
          }));
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => UserProfile(name: 'A')),
          ChangeNotifierProvider(create: (_) => TransactionModel()),
          ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
          ChangeNotifierProvider(create: (_) => InvestmentModel()),
        ],
        child: const MaterialApp(home: DashboardScreen()),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Entradas'));
      await tester.pumpAndSettle();

      expect(find.text('Editar Transação'), findsNothing);
      expect(find.text('Adicionar Transação'), findsWidgets);
    });
  });
}
