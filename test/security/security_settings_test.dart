import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumina_finances/security/password_hasher.dart';
import 'package:lumina_finances/security/pin_service.dart';
import 'package:lumina_finances/security/security_keys.dart';
import 'package:lumina_finances/security/security_service.dart';
import 'package:lumina_finances/security/security_settings_screen.dart';

import '../helpers/seed.dart';

const _e = 'a@x.dev';
const _fast = PasswordHasher(memory: 64, iterations: 1, useIsolate: false);

void main() {
  late PinService pins;

  Future<void> open(WidgetTester t) async {
    await t.runAsync(() => seedLegacyPrefs({
          'users': jsonEncode([
            {'name': 'A', 'email': _e, 'profileType': 'Pessoal'}
          ]),
          'loggedUserEmail': _e,
        }));
    pins = PinService(hasher: _fast);
    SecurityService.instance = SecurityService(
      pins: pins,
      biometricAvailable: () async => true,
      biometricPrompt: () async => true,
    );
    await t.pumpWidget(const MaterialApp(home: SecuritySettingsScreen()));
    await t.pumpAndSettle();
  }

  Future<void> type(WidgetTester t, String text) async {
    await t.enterText(find.byType(TextField).last, text);
    await t.pump();
  }

  testWidgets('ligar PIN: criar e confirmar abre os dois diálogos e grava',
      (t) async {
    await open(t);
    await t.tap(find.text('Bloqueio com PIN'));
    await t.pumpAndSettle();
    expect(find.text('Criar PIN'), findsOneWidget);
    await type(t, '123456');
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    expect(find.text('Confirmar PIN'), findsOneWidget);
    await type(t, '123456');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();

    expect(await pins.isConfigured(_e), isTrue);
    expect((await pins.verify(_e, '123456')).status, PinStatus.ok);
    expect(find.text('PIN configurado.'), findsOneWidget);
    final sw = t.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Bloqueio com PIN'));
    expect(sw.value, isTrue);
  });

  testWidgets('PINs diferentes não gravam', (t) async {
    await open(t);
    await t.tap(find.text('Bloqueio com PIN'));
    await t.pumpAndSettle();
    await type(t, '123456');
    await t.tap(find.text('Continuar'));
    await t.pumpAndSettle();
    await type(t, '654321');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(await pins.isConfigured(_e), isFalse);
    expect(find.text('Os PINs não coincidem.'), findsOneWidget);
  });

  testWidgets('estado real aparece ao abrir e desligar PIN/biometria pede '
      'o PIN atual', (t) async {
    await open(t);
    await t.runAsync(() async {
      await pins.setPin(_e, '111111');
      await const FlutterSecureStorage()
          .write(key: SecurityKeys.biometric(_e), value: '1');
    });
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(const MaterialApp(home: SecuritySettingsScreen()));
    await t.pumpAndSettle();
    bool on(String label) => t
        .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label))
        .value;
    expect(on('Bloqueio com PIN'), isTrue);
    expect(on('Biometria'), isTrue);

    // desligar biometria: PIN errado não desliga
    await t.tap(find.text('Biometria'));
    await t.pumpAndSettle();
    expect(find.text('Confirme que é você'), findsOneWidget);
    await t.enterText(find.byKey(ReauthKeys.field), '000000');
    await t.tap(find.byKey(ReauthKeys.confirm));
    await t.pumpAndSettle();
    expect(find.text('PIN incorreto.'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(on('Biometria'), isTrue);
    expect(await const FlutterSecureStorage().read(key: SecurityKeys.biometric(_e)), '1');

    // desligar PIN com o PIN certo
    await t.tap(find.text('Bloqueio com PIN'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(ReauthKeys.field), '111111');
    await t.tap(find.byKey(ReauthKeys.confirm));
    await t.pumpAndSettle();
    expect(await pins.isConfigured(_e), isFalse);
    expect(on('Bloqueio com PIN'), isFalse);
  });
}
