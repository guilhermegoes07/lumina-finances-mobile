import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/security/migration_v1.dart';
import 'package:lumina_finances/security/secure_store.dart';
import 'package:lumina_finances/security/security_keys.dart';

const _e = 'Ana@X.dev';
final _users = jsonEncode([
  {'name': 'Ana', 'email': _e, 'passwordHash': 'abc', 'profileType': 'Pessoal'}
]);

Map<String, Object> _legacy() => {
      'users': _users,
      'loggedUserEmail': _e,
      'isDarkMode': true,
      'transactions_$_e': ['{"id":1}', '{"id":2}'],
      'goals_$_e': ['{"id":"g"}'],
      'investments_$_e': ['{"id":3}'],
      'bankAccounts_$_e': ['{"name":"Nubank"}'],
      'spendingLimits_$_e': ['{"category":"Lazer"}'],
      'userProfile_$_e': '{"name":"Ana"}',
      'spendingLimits': ['{"category":"global"}'],
      'pref_${_e}_pinHash': 'sha256-do-pin',
      'pref_${_e}_pinEnabled': true,
      'pref_${_e}_biometricEnabled': true,
      'pref_${_e}_notificationsEnabled': false,
    };

Future<(SharedPreferences, SecureStore)> _setup() async {
  SharedPreferences.setMockInitialValues(_legacy());
  FlutterSecureStorage.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final key = await AesGcm.with256bits().newSecretKey();
  return (prefs, SecureStore(prefs, key));
}

Future<void> _expectMigrated(SharedPreferences prefs, SecureStore s) async {
  // nada de dado financeiro em claro
  for (final k in [
    'users',
    'transactions_$_e',
    'goals_$_e',
    'investments_$_e',
    'bankAccounts_$_e',
    'spendingLimits_$_e',
    'userProfile_$_e',
    'spendingLimits',
    'pref_${_e}_pinHash',
    'pref_${_e}_pinEnabled',
    'pref_${_e}_biometricEnabled',
  ]) {
    expect(prefs.containsKey(k), isFalse, reason: k);
  }
  expect(await s.readList('transactions_$_e'), ['{"id":1}', '{"id":2}']);
  expect(await s.readList('goals_$_e'), ['{"id":"g"}']);
  expect(await s.readList('investments_$_e'), ['{"id":3}']);
  expect(await s.readList('bankAccounts_$_e'), ['{"name":"Nubank"}']);
  expect(await s.readList('spendingLimits_$_e'), ['{"category":"Lazer"}']);
  expect(await s.readList('spendingLimits'), ['{"category":"global"}']);
  expect(await s.readString('userProfile_$_e'), '{"name":"Ana"}');
  final users = await s.readJson('users') as List;
  expect(users.single['email'], _e);
  // senha sha256 legada embrulhada em Argon2id; o sha256 cru some
  expect(users.single.containsKey('passwordHash'), isFalse);
  expect(users.single['password']['alg'], 'argon2id-wrap-sha256');
  expect(jsonEncode(users), isNot(contains('"abc"')));
  // preferências inofensivas continuam em claro
  expect(prefs.getBool('isDarkMode'), isTrue);
  expect(prefs.getBool('pref_${_e}_notificationsEnabled'), isFalse);
  expect(prefs.getString('loggedUserEmail'), _e);
  // PIN legado descartado com aviso; biometria vai para o Keychain/Keystore
  expect(prefs.getBool(SecurityKeys.pinResetNotice(_e)), isTrue);
  expect(await const FlutterSecureStorage().read(key: SecurityKeys.biometric(_e)),
      '1');
  expect(prefs.getInt(MigrationV1.versionKey), 1);
}

void main() {
  test('cifra tudo, apaga o texto puro e mantém o que é inofensivo', () async {
    final (prefs, s) = await _setup();
    await MigrationV1.run(prefs: prefs, store: s);
    await _expectMigrated(prefs, s);
  });

  test('rodar de novo não muda nada (idempotente)', () async {
    final (prefs, s) = await _setup();
    await MigrationV1.run(prefs: prefs, store: s);
    final snapshot = {
      for (final k in s.keys) k: await s.readString(k),
    };
    await MigrationV1.run(prefs: prefs, store: s);
    await _expectMigrated(prefs, s);
    expect({for (final k in s.keys) k: await s.readString(k)}, snapshot);
  });

  test('queda no meio: nada se perde e a segunda rodada termina', () async {
    final (prefs, s) = await _setup();
    var writes = 0;
    await expectLater(
      MigrationV1.run(
        prefs: prefs,
        store: s,
        debugAfterEncryptedWrite: (key) {
          if (++writes == 3) throw StateError('app morto aqui');
        },
      ),
      throwsStateError,
    );
    expect(prefs.getInt(MigrationV1.versionKey), isNull);
    // cada dado existe cifrado OU em claro (nunca sumiu)
    for (final k in ['transactions_$_e', 'goals_$_e', 'investments_$_e', 'spendingLimits']) {
      expect(s.containsKey(k) || prefs.containsKey(k), isTrue, reason: k);
    }
    await MigrationV1.run(prefs: prefs, store: s);
    await _expectMigrated(prefs, s);
  });

  test('cópia cifrada divergente é refeita a partir do texto puro', () async {
    final (prefs, s) = await _setup();
    await s.writeList('transactions_$_e', ['{"id":999}']); // resto de outra rodada
    await MigrationV1.run(prefs: prefs, store: s);
    expect(await s.readList('transactions_$_e'), ['{"id":1}', '{"id":2}']);
  });
}
