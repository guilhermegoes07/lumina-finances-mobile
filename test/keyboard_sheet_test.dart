import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/screens/financial_goals_screen.dart';

void main() {
  testWidgets('formulário de nova meta fica acima do teclado', (tester) async {
    const e = 'a@teste.dev';
    SharedPreferences.setMockInitialValues({
      'users': jsonEncode([
        {'name': 'A', 'email': e, 'passwordHash': '', 'profileType': 'Pessoal'}
      ]),
      'loggedUserEmail': e,
    });
    // iPhone (390x844 pontos) com teclado de 340 pontos.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TransactionModel()),
        ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
      ],
      child: const MaterialApp(home: FinancialGoalsScreen()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Criar meta'));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    await tester.pumpAndSettle();

    final topoDoTeclado = 844.0 - 340.0;
    final campo = find.widgetWithText(TextFormField, 'Valor a atingir (R\$)');
    expect(campo, findsOneWidget);
    // O sheet rola: garante que o campo pode ser trazido à vista e fica
    // inteiro acima do teclado.
    await tester.ensureVisible(campo);
    await tester.pumpAndSettle();
    expect(tester.getRect(campo).bottom, lessThanOrEqualTo(topoDoTeclado));
  });
}
