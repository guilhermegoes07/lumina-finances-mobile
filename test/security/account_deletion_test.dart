import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/security/key_manager.dart';
import 'package:lumina_finances/security/security_keys.dart';
import 'package:lumina_finances/security/user_data_repository.dart';
import 'package:lumina_finances/services/account_deletion_service.dart';

import '../helpers/seed.dart';

const _a = 'a@x.dev';
const _b = 'b@x.dev';

Map<String, Object> _user(String e) =>
    {'name': e, 'email': e, 'profileType': 'Pessoal'};

void main() {
  test('apaga tudo do usuário e preserva o outro; o último leva a DEK e o banco',
      () async {
    await seedLegacyPrefs({
      'users': jsonEncode([_user(_a), _user(_b)]),
      'loggedUserEmail': _a,
      'transactions_$_a': ['{"id":1}'],
      'goals_$_a': ['{"id":"g"}'],
      'transactions_$_b': ['{"id":2}'],
      'pref_${_a}_notificationsEnabled': true,
      'pref_${_b}_notificationsEnabled': true,
      'isDarkMode': true,
    });
    final repo = UserDataRepository.instance;
    await repo.writeUserJson('initialBalance', 50);
    const ss = FlutterSecureStorage();
    for (final e in [_a, _b]) {
      await ss.write(key: SecurityKeys.pin(e), value: '{}');
      await ss.write(key: SecurityKeys.pinAttempts(e), value: '3');
      await ss.write(key: SecurityKeys.biometric(e), value: '1');
    }
    var dbDeleted = 0;
    var filesCleaned = 0;
    final svc = AccountDeletionService(
      deleteDatabase: () async => dbDeleted++,
      deleteFiles: () async => filesCleaned++,
    );
    final dekBefore = await ss.read(key: KeyManager.dekKey);

    await svc.deleteCurrentAccount();

    final prefs = await SharedPreferences.getInstance();
    final store = await repo.store;
    expect(store.keys.where((k) => k.endsWith('_$_a')), isEmpty);
    expect(prefs.getKeys().where((k) => k.contains(_a)), isEmpty);
    for (final k in SecurityKeys.allSecureFor(_a)) {
      expect(await ss.read(key: k), isNull, reason: k);
    }
    expect((await repo.readUsers()).map((u) => u['email']), [_b]);
    // o outro usuário continua inteiro
    expect(await repo.readList('transactions_$_b'), ['{"id":2}']);
    expect(prefs.getBool('pref_${_b}_notificationsEnabled'), isTrue);
    expect(await ss.read(key: SecurityKeys.pin(_b)), '{}');
    expect(await ss.read(key: KeyManager.dekKey), dekBefore);
    expect(dbDeleted, 0);
    expect(filesCleaned, 1);
    expect(prefs.getBool('isDarkMode'), isTrue);

    // B entra e exclui: era o último
    await prefs.setString('loggedUserEmail', _b);
    await svc.deleteCurrentAccount();
    expect((await repo.store).keys, isEmpty);
    expect(await ss.read(key: KeyManager.dekKey), isNot(dekBefore));
    expect(prefs.getKeys().where((k) => k.contains(_b)), isEmpty);
    expect(dbDeleted, 1);
    expect(await repo.readUsers(), isEmpty);
  });
}
