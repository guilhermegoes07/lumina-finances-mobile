import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumina_finances/security/pin_service.dart';
import 'package:lumina_finances/security/security_keys.dart';

const _e = 'a@x.dev';

void main() {
  late DateTime now;
  PinService svc() => PinService(clock: () => now);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    now = DateTime(2026, 12, 2, 10);
  });

  test('PIN tem 6 dígitos e o verificador não guarda o PIN', () async {
    expect(() => svc().setPin(_e, '1234'), throwsArgumentError);
    expect(() => svc().setPin(_e, '12345a'), throwsArgumentError);
    await svc().setPin(_e, '135790');
    final raw = await const FlutterSecureStorage().read(key: SecurityKeys.pin(_e));
    expect(raw, contains('argon2id'));
    expect(raw, isNot(contains('135790')));
    expect((await svc().verify(_e, '135790')).status, PinStatus.ok);
  });

  test('backoff: 1–4 livres, 5ª 30 s, 6ª 1 min, 7ª 5 min, 8ª 15 min, 9ª 1 h, '
      '10ª desativa (sem apagar dados)', () async {
    await svc().setPin(_e, '111111');
    for (var i = 1; i <= 4; i++) {
      final r = await svc().verify(_e, '000000');
      expect(r.status, PinStatus.wrong, reason: 'tentativa $i');
      expect(r.lockedUntil, isNull);
    }
    final esperas = {
      5: const Duration(seconds: 30),
      6: const Duration(minutes: 1),
      7: const Duration(minutes: 5),
      8: const Duration(minutes: 15),
      9: const Duration(hours: 1),
    };
    for (final e in esperas.entries) {
      final r = await svc().verify(_e, '000000');
      expect(r.status, PinStatus.locked, reason: 'tentativa ${e.key}');
      expect(r.lockedUntil, now.add(e.value));
      // Durante a espera nem o PIN certo é aceito (e não conta tentativa).
      now = now.add(e.value - const Duration(seconds: 1));
      expect((await svc().verify(_e, '111111')).status, PinStatus.locked);
      now = now.add(const Duration(seconds: 1));
    }
    final r10 = await svc().verify(_e, '000000');
    expect(r10.status, PinStatus.disabled);
    expect((await svc().verify(_e, '111111')).status, PinStatus.disabled);
    expect(await svc().isConfigured(_e), isTrue); // bloqueio continua exigido
    expect(await svc().isUsable(_e), isFalse); // só a senha da conta
  });

  test('acerto zera o contador; contador sobrevive a reiniciar o app', () async {
    await svc().setPin(_e, '222222');
    for (var i = 0; i < 4; i++) {
      await svc().verify(_e, '000000');
    }
    expect((await svc().verify(_e, '222222')).status, PinStatus.ok);
    for (var i = 0; i < 4; i++) {
      expect((await svc().verify(_e, '000000')).status, PinStatus.wrong);
    }
    // nova instância (app reaberto) enxerga a 5ª falha e o bloqueio
    expect((await PinService(clock: () => now).verify(_e, '000000')).status,
        PinStatus.locked);
    expect((await PinService(clock: () => now).verify(_e, '222222')).status,
        PinStatus.locked);
  });

  test('configurar PIN novo reativa depois de desativado', () async {
    await svc().setPin(_e, '333333');
    await const FlutterSecureStorage()
        .write(key: SecurityKeys.pinAttempts(_e), value: '10');
    expect(await svc().isUsable(_e), isFalse);
    await svc().setPin(_e, '444444');
    expect(await svc().isUsable(_e), isTrue);
    expect((await svc().verify(_e, '444444')).status, PinStatus.ok);
    await svc().removePin(_e);
    expect(await svc().isConfigured(_e), isFalse);
  });
}
