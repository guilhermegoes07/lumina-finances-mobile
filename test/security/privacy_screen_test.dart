import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/investment.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/models/user_profile.dart';
import 'package:lumina_finances/screens/privacy_screen.dart';
import 'package:lumina_finances/security/password_hasher.dart';
import 'package:lumina_finances/security/pin_service.dart';
import 'package:lumina_finances/security/security_service.dart';
import 'package:lumina_finances/services/account_deletion_service.dart';
import 'package:lumina_finances/services/auth_service.dart';

import '../helpers/seed.dart';

const _fast = PasswordHasher(memory: 64, iterations: 1, useIsolate: false);

class _FakeDeletion extends AccountDeletionService {
  int calls = 0;
  @override
  Future<void> deleteCurrentAccount() async => calls++;
}

void main() {
  testWidgets('excluir conta: senha + digitar EXCLUIR; senha errada não apaga',
      (t) async {
    AuthService.hasher = _fast;
    addTearDown(() => AuthService.hasher = const PasswordHasher());
    SecurityService.instance = SecurityService(pins: PinService(hasher: _fast));
    final record = await t.runAsync(() => _fast.hash('senha-boa-1'));
    await t.runAsync(() => seedLegacyPrefs({
          'users': jsonEncode([
            {'name': 'Ana', 'email': 'a@x.dev', 'profileType': 'Pessoal', 'password': record}
          ]),
          'loggedUserEmail': 'a@x.dev',
        }));
    final del = _FakeDeletion();
    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => UserProfile(name: 'Ana')),
        ChangeNotifierProvider(create: (_) => TransactionModel()),
        ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
        ChangeNotifierProvider(create: (_) => InvestmentModel()),
      ],
      child: MaterialApp(home: PrivacyScreen(deletion: del)),
    ));
    await t.pumpAndSettle();

    Future<void> start() async {
      await t.tap(find.text('Excluir conta e dados'));
      await t.pumpAndSettle();
      await t.tap(find.text('Continuar'));
      await t.pumpAndSettle();
    }

    await start();
    await t.enterText(find.byKey(ReauthKeys.field), 'errada');
    await t.tap(find.byKey(ReauthKeys.confirm));
    await t.pumpAndSettle();
    expect(find.text('Senha incorreta.'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(del.calls, 0);

    await start();
    await t.enterText(find.byKey(ReauthKeys.field), 'senha-boa-1');
    await t.tap(find.byKey(ReauthKeys.confirm));
    await t.pumpAndSettle();
    expect(find.text('Última confirmação'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'excluir agora');
    await t.pump();
    final btn = t.widget<TextButton>(find.widgetWithText(TextButton, 'Excluir'));
    expect(btn.onPressed, isNull);
    await t.enterText(find.byType(TextField).last, 'EXCLUIR');
    await t.pump();
    await t.tap(find.widgetWithText(TextButton, 'Excluir'));
    await t.pumpAndSettle();

    expect(del.calls, 1);
    expect(await t.runAsync(AuthService.isLoggedIn), isFalse);
    expect(find.text('Conta e dados excluídos.'), findsOneWidget);
  });
}
