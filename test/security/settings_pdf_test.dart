import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/models/app_settings.dart';
import 'package:lumina_finances/models/financial_goal.dart';
import 'package:lumina_finances/models/investment.dart';
import 'package:lumina_finances/models/transaction.dart';
import 'package:lumina_finances/models/user_profile.dart';
import 'package:lumina_finances/screens/settings_screen.dart';
import 'package:lumina_finances/security/password_hasher.dart';
import 'package:lumina_finances/security/pin_service.dart';
import 'package:lumina_finances/security/security_service.dart';
import 'package:lumina_finances/services/auth_service.dart';

import '../helpers/seed.dart';

const _fast = PasswordHasher(memory: 64, iterations: 1, useIsolate: false);

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  testWidgets('Exportar Dados > PDF: pede a senha, mostra "Visualizar" e não '
      'deixa o PDF no disco', (t) async {
    final tmp = Directory.systemTemp.createTempSync('lumina_pdf_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (call) async => tmp.path);
    AuthService.hasher = _fast;
    addTearDown(() => AuthService.hasher = const PasswordHasher());
    SecurityService.instance = SecurityService(pins: PinService(hasher: _fast));

    final record = await t.runAsync(() => _fast.hash('senha-boa-1'));
    await t.runAsync(() => seedLegacyPrefs({
          'users': jsonEncode([
            {'name': 'Ana', 'email': 'a@x.dev', 'profileType': 'Pessoal', 'password': record}
          ]),
          'loggedUserEmail': 'a@x.dev',
          'goals_a@x.dev': [
            jsonEncode(FinancialGoal(name: 'Carro', targetAmount: 1000).toJson())
          ],
        }));
    t.view.physicalSize = const Size(900, 3000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);

    await t.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppSettings()),
        ChangeNotifierProvider(create: (_) => UserProfile(name: 'Ana', email: 'a@x.dev')),
        ChangeNotifierProvider(create: (_) => TransactionModel()),
        ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
        ChangeNotifierProvider(create: (_) => InvestmentModel()),
      ],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await t.pumpAndSettle();

    await t.tap(find.text('Exportar Dados'));
    await t.pumpAndSettle();
    await t.tap(find.text('Metas Financeiras'));
    await t.pumpAndSettle();
    expect(find.text('Exportar relatório'), findsOneWidget);
    await t.enterText(find.byKey(ReauthKeys.field), 'senha-boa-1');
    await t.tap(find.byKey(ReauthKeys.confirm));
    for (var i = 0; i < 30 && find.textContaining('PDF gerado').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
    expect(find.textContaining('PDF gerado'), findsOneWidget);
    expect(find.text('Visualizar'), findsOneWidget);
    expect(tmp.listSync().whereType<File>().where((f) => f.path.endsWith('.pdf')),
        isEmpty);
  });
}
