import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:lumina_finances/security/app_lock_controller.dart';
import 'package:lumina_finances/security/lock_gate.dart';
import 'package:lumina_finances/security/pin_service.dart';
import 'package:lumina_finances/services/auth_service.dart';

class FakeAuth implements LockAuthenticator {
  bool loggedIn = true;
  bool lock = true;
  bool consent = false;
  bool pinUsable = true;
  bool bio = false;
  int bioCalls = 0;
  bool bioResult = false;
  Duration graceValue = const Duration(seconds: 30);
  String pin = '123456';
  String password = 'senha-boa';
  List<String> notices = [];

  @override
  Future<bool> isLoggedIn() async => loggedIn;
  @override
  Future<bool> lockRequired() async => lock;
  @override
  Future<bool> consentRequired() async => consent;
  @override
  Future<Duration> grace() async => graceValue;
  @override
  Future<LockOptions> options() async => LockOptions(
      pinUsable: pinUsable, pinDisabledByAttempts: !pinUsable, biometricEnabled: bio);
  @override
  Future<PinCheck> verifyPin(String p) async =>
      PinCheck(p == pin ? PinStatus.ok : PinStatus.wrong);
  @override
  Future<bool> verifyPassword(String p) async => p == password;
  @override
  Future<bool> authenticateBiometric() async {
    bioCalls++;
    return bioResult;
  }

  bool consentAccepted = false;
  @override
  Future<void> acceptConsent() async {
    consentAccepted = true;
    consent = false;
  }

  @override
  Future<List<String>> takeNotices() async {
    final n = notices;
    notices = [];
    return n;
  }
}

void main() {
  late FakeAuth auth;
  late DateTime now;
  late AppLockController c;

  Future<void> pumpApp(WidgetTester tester, {bool mac = false}) async {
    c = AppLockController(auth: auth, clock: () => now, isMacOS: mac);
    await c.bootstrap();
    addTearDown(c.dispose);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        scaffoldMessengerKey: appMessengerKey,
        builder: (context, child) => LockGate(child: child!),
        home: const Scaffold(body: Text('SALDO SECRETO')),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder secret() => find.text('SALDO SECRETO', skipOffstage: true);
  Future<void> life(WidgetTester t, List<AppLifecycleState> states) async {
    for (final s in states) {
      t.binding.handleAppLifecycleStateChanged(s);
      await t.pump();
    }
  }

  const toBackground = [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ];
  const toForeground = [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ];

  setUp(() {
    auth = FakeAuth();
    now = DateTime(2026, 12, 2, 10);
  });

  testWidgets('abre bloqueado e só mostra o app depois do PIN certo',
      (tester) async {
    await pumpApp(tester);
    expect(secret(), findsNothing);
    expect(find.text('Digite seu PIN'), findsOneWidget);

    await tester.enterText(find.byKey(LockScreenKeys.pinField), '000000');
    await tester.tap(find.byKey(LockScreenKeys.unlock));
    await tester.pumpAndSettle();
    expect(find.text('PIN incorreto.'), findsOneWidget);
    expect(secret(), findsNothing);

    await tester.enterText(find.byKey(LockScreenKeys.pinField), '123456');
    await tester.tap(find.byKey(LockScreenKeys.unlock));
    await tester.pumpAndSettle();
    expect(secret(), findsOneWidget);
    expect(c.locked, isFalse);
  });

  testWidgets('sem bloqueio configurado abre direto', (tester) async {
    auth.lock = false;
    await pumpApp(tester);
    expect(secret(), findsOneWidget);
  });

  testWidgets('senha da conta desbloqueia (link "Entrar com a senha da conta")',
      (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Entrar com a senha da conta'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(LockScreenKeys.passwordField), 'senha-boa');
    await tester.tap(find.byKey(LockScreenKeys.unlock));
    await tester.pumpAndSettle();
    expect(secret(), findsOneWidget);
  });

  testWidgets('inactive põe capa de privacidade sem bloquear; volta rápido não '
      'bloqueia; fora além da tolerância bloqueia', (tester) async {
    auth.lock = true;
    await pumpApp(tester);
    await c.unlock();
    await tester.pumpAndSettle();

    await life(tester, [AppLifecycleState.inactive]);
    expect(c.privacyCover, isTrue);
    expect(find.byKey(LockGateKeys.privacyCover), findsOneWidget);
    expect(c.locked, isFalse);
    await life(tester, [AppLifecycleState.resumed]);
    expect(find.byKey(LockGateKeys.privacyCover), findsNothing);
    expect(secret(), findsOneWidget);

    await life(tester, toBackground);
    now = now.add(const Duration(seconds: 29));
    await life(tester, toForeground);
    expect(c.locked, isFalse);
    expect(secret(), findsOneWidget);

    await life(tester, toBackground);
    now = now.add(const Duration(seconds: 30));
    await life(tester, toForeground);
    await tester.pumpAndSettle();
    expect(c.locked, isTrue);
    expect(secret(), findsNothing);
  });

  testWidgets('seletor/compartilhamento (runUnlocked) e prompt de biometria '
      'não bloqueiam ao voltar', (tester) async {
    await pumpApp(tester);
    await c.unlock();
    await tester.pumpAndSettle();

    await c.runUnlocked(() async {
      await life(tester, toBackground);
      now = now.add(const Duration(minutes: 10));
    });
    await life(tester, toForeground);
    expect(c.locked, isFalse);

    await c.runAuth(() async {
      await life(tester, toBackground);
      now = now.add(const Duration(minutes: 10));
    });
    await life(tester, toForeground);
    expect(c.locked, isFalse);
  });

  testWidgets('voltar do sistema não navega o app escondido', (tester) async {
    auth.lock = true;
    await pumpApp(tester);
    await c.unlock();
    await tester.pumpAndSettle();
    appNavigatorKey.currentState!.push(MaterialPageRoute(
        builder: (_) => const Scaffold(body: Text('DETALHE'))));
    await tester.pumpAndSettle();
    c.lockNow();
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(c.locked, isTrue);
    await c.unlock();
    await tester.pumpAndSettle();
    expect(find.text('DETALHE'), findsOneWidget);
  });

  testWidgets('logout zera o bloqueio', (tester) async {
    await pumpApp(tester);
    expect(c.locked, isTrue);
    auth.loggedIn = false;
    AuthService.sessionEpoch.value++;
    await tester.pumpAndSettle();
    expect(c.locked, isFalse);
    expect(secret(), findsOneWidget);
  });

  testWidgets('biometria abre sozinha uma única vez por bloqueio',
      (tester) async {
    auth.bio = true;
    await pumpApp(tester);
    expect(auth.bioCalls, 1);
    await tester.pumpWidget(const SizedBox()); // rebuild completo
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: MaterialApp(
        builder: (context, child) => LockGate(child: child!),
        home: const Scaffold(body: Text('SALDO SECRETO')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(auth.bioCalls, 1);
    auth.bioResult = true;
    await tester.tap(find.text('Usar biometria'));
    await tester.pumpAndSettle();
    expect(auth.bioCalls, 2);
    expect(c.locked, isFalse);
  });

  testWidgets('PIN desativado por tentativas: só senha', (tester) async {
    auth.pinUsable = false;
    auth.bio = true;
    await pumpApp(tester);
    expect(find.byKey(LockScreenKeys.pinField), findsNothing);
    expect(find.byKey(LockScreenKeys.passwordField), findsOneWidget);
    expect(find.text('Usar biometria'), findsNothing);
    expect(auth.bioCalls, 0);
  });

  testWidgets('macOS: perder o foco não cobre; 5 min sem foco bloqueia',
      (tester) async {
    await pumpApp(tester, mac: true);
    await c.unlock();
    await tester.pumpAndSettle();
    await life(tester, [AppLifecycleState.inactive]);
    expect(c.privacyCover, isFalse);
    await tester.pump(const Duration(minutes: 4));
    expect(c.locked, isFalse);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(c.locked, isTrue);
    expect(secret(), findsNothing);
  });

  testWidgets('consentimento pendente aparece depois do desbloqueio e segura o '
      'app até aceitar', (tester) async {
    auth.consent = true;
    await pumpApp(tester);
    expect(find.text('Digite seu PIN'), findsOneWidget);
    expect(find.byKey(LockGateKeys.consent), findsNothing);
    await tester.enterText(find.byKey(LockScreenKeys.pinField), '123456');
    await tester.tap(find.byKey(LockScreenKeys.unlock));
    await tester.pumpAndSettle();
    expect(find.byKey(LockGateKeys.consent), findsOneWidget);
    expect(secret(), findsNothing);
    expect(await c.didPopRoute(), isTrue);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Aceitar e continuar'));
    await tester.pumpAndSettle();
    expect(auth.consentAccepted, isTrue);
    expect(secret(), findsOneWidget);
  });
}
