import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:intl/date_symbol_data_local.dart';
import 'package:lumina_finances/models/app_settings.dart';
import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/investment.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/models/user_profile.dart';
import 'package:lumina_finances/screens/login_screen.dart';
import 'package:lumina_finances/security/password_hasher.dart';
import 'package:lumina_finances/security/privacy_policy.dart';
import 'package:lumina_finances/services/auth_service.dart';

import '../helpers/seed.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('cadastro: consentimento desmarcado bloqueia o botão; aceite é '
      'gravado com versão e data', (t) async {
    AuthService.hasher =
        const PasswordHasher(memory: 64, iterations: 1, useIsolate: false);
    addTearDown(() => AuthService.hasher = const PasswordHasher());
    await t.runAsync(() => seedLegacyPrefs({}));
    t.view.physicalSize = const Size(1600, 1400);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppSettings()),
        ChangeNotifierProvider(create: (_) => UserProfile()),
        ChangeNotifierProvider(create: (_) => TransactionModel()),
        ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
        ChangeNotifierProvider(create: (_) => InvestmentModel()),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ));
    await t.pumpAndSettle();

    expect(find.text('Seus dados ficam com você'), findsOneWidget);
    expect(find.textContaining('criptografadas'), findsOneWidget);
    final cb = t.widget<Checkbox>(find.byType(Checkbox));
    expect(cb.value, isFalse);

    await t.enterText(find.byType(TextFormField).at(0), 'Ana');
    await t.enterText(find.byType(TextFormField).at(1), ' Ana+teste@Gmail.com ');
    await t.enterText(find.byType(TextFormField).at(2), 'senha-boa-1');
    final btn = find.widgetWithText(ElevatedButton, 'Criar Conta');
    expect(t.widget<ElevatedButton>(btn).onPressed, isNull);

    await t.tap(find.byType(Checkbox));
    await t.pump();
    expect(t.widget<ElevatedButton>(btn).onPressed, isNotNull);
    await t.tap(btn);
    // Depois do cadastro o app abre a HomeShell (tem animações contínuas).
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }

    Map<String, dynamic>? u;
    AuthService.getCurrentUser().then((v) => u = v);
    await t.pump();
    expect(u!['email'], 'ana+teste@gmail.com');
    expect((u!['consent'] as Map)['policyVersion'], kPrivacyPolicyVersion);
    await t.pumpWidget(const SizedBox());
  });
}
