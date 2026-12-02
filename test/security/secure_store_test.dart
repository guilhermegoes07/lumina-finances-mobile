import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/security/secure_store.dart';

Future<SecureStore> _store(SharedPreferences prefs) async {
  final key = await AesGcm.with256bits().newSecretKey();
  return SecureStore(prefs, key);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('ida e volta: lista e JSON gravados cifrados, nada em claro', () async {
    final prefs = await SharedPreferences.getInstance();
    final s = await _store(prefs);
    await s.writeList('transactions_a@x.dev', ['{"title":"Mercado"}']);
    await s.writeJson('users', [
      {'email': 'a@x.dev'}
    ]);

    expect(await s.readList('transactions_a@x.dev'), ['{"title":"Mercado"}']);
    expect(await s.readJson('users'), [
      {'email': 'a@x.dev'}
    ]);
    final raw = prefs.getString('enc.transactions_a@x.dev')!;
    expect(raw.contains('Mercado'), isFalse);
    expect(utf8.decode(base64Decode(raw), allowMalformed: true),
        isNot(contains('Mercado')));
    // versão 1 | nonce 12 | ciphertext | tag 16
    final bytes = base64Decode(raw);
    expect(bytes.first, 1);
    expect(bytes.length, 1 + 12 + '["{\\"title\\":\\"Mercado\\"}"]'.length + 16);
    expect(prefs.getKeys().where((k) => !k.startsWith('enc.')), isEmpty);
  });

  test('blob movido para outra chave (AAD diferente) é rejeitado', () async {
    final prefs = await SharedPreferences.getInstance();
    final s = await _store(prefs);
    await s.writeList('transactions_a@x.dev', ['x']);
    await prefs.setString(
        'enc.transactions_b@x.dev', prefs.getString('enc.transactions_a@x.dev')!);
    expect(() => s.readList('transactions_b@x.dev'),
        throwsA(isA<SecureStoreException>()));
  });

  test('blob adulterado é rejeitado', () async {
    final prefs = await SharedPreferences.getInstance();
    final s = await _store(prefs);
    await s.writeList('goals_a@x.dev', ['meta']);
    final bytes = base64Decode(prefs.getString('enc.goals_a@x.dev')!);
    bytes[20] ^= 0x01;
    await prefs.setString('enc.goals_a@x.dev', base64Encode(bytes));
    expect(() => s.readList('goals_a@x.dev'),
        throwsA(isA<SecureStoreException>()));
  });

  test('outra DEK não decifra', () async {
    final prefs = await SharedPreferences.getInstance();
    final s1 = await _store(prefs);
    await s1.writeList('goals_a@x.dev', ['meta']);
    final s2 = await _store(prefs);
    expect(() => s2.readList('goals_a@x.dev'),
        throwsA(isA<SecureStoreException>()));
  });

  test('removeAllForUser apaga só as chaves do usuário', () async {
    final prefs = await SharedPreferences.getInstance();
    final s = await _store(prefs);
    await s.writeList('transactions_a@x.dev', ['1']);
    await s.writeJson('initialBalance_a@x.dev', 10);
    await s.writeList('transactions_b_a@x.dev', ['2']); // e-mail "b_a@x.dev"
    await s.writeList('transactions_b@x.dev', ['3']);
    await s.removeAllForUser('a@x.dev');
    expect(await s.readList('transactions_a@x.dev'), isNull);
    expect(await s.readJson('initialBalance_a@x.dev'), isNull);
    expect(await s.readList('transactions_b_a@x.dev'), ['2']);
    expect(await s.readList('transactions_b@x.dev'), ['3']);
  });
}
