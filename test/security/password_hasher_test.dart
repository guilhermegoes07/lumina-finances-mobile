import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:lumina_finances/security/password_hasher.dart';

String _sha(String s) => sha256.convert(utf8.encode(s)).toString();

void main() {
  const hasher = PasswordHasher();

  test('Argon2id com os parâmetros do plano e salt aleatório', () async {
    final r1 = await hasher.hash('senha-forte-1');
    final r2 = await hasher.hash('senha-forte-1');
    expect(r1['alg'], 'argon2id');
    expect([r1['m'], r1['t'], r1['p']], [19456, 2, 1]);
    expect(base64Decode(r1['salt'] as String), hasLength(16));
    expect(base64Decode(r1['hash'] as String), hasLength(32));
    expect(r1['salt'], isNot(r2['salt']));
    expect(r1['hash'], isNot(r2['hash']));
    expect(await hasher.verify('senha-forte-1', r1), isTrue);
    expect(await hasher.verify('senha-forte-2', r1), isFalse);
    expect(hasher.needsRehash(r1), isFalse);
  });

  test('legado sha256 embrulhado verifica com a senha original', () async {
    final legacy = _sha('minhasenha');
    final wrapped = await hasher.wrapLegacySha256(legacy);
    expect(wrapped['alg'], 'argon2id-wrap-sha256');
    expect(jsonEncode(wrapped), isNot(contains(legacy)));
    expect(await hasher.verify('minhasenha', wrapped), isTrue);
    expect(await hasher.verify('outra', wrapped), isFalse);
    expect(hasher.needsRehash(wrapped), isTrue);
  });

  test('registro inválido ou adulterado nunca verifica', () async {
    final r = await hasher.hash('abc12345');
    expect(await hasher.verify('abc12345', {...r, 'hash': base64Encode(List.filled(32, 0))}), isFalse);
    expect(await hasher.verify('abc12345', {...r, 'alg': 'md5'}), isFalse);
    expect(await hasher.verify('abc12345', const {}), isFalse);
    // parâmetros absurdos (DoS) são recusados
    expect(await hasher.verify('abc12345', {...r, 'm': 1 << 30}), isFalse);
  });

  test('comparação em tempo constante', () {
    expect(PasswordHasher.constantTimeEquals([1, 2, 3], [1, 2, 3]), isTrue);
    expect(PasswordHasher.constantTimeEquals([1, 2, 3], [1, 2, 4]), isFalse);
    expect(PasswordHasher.constantTimeEquals([1, 2], [1, 2, 3]), isFalse);
  });
}
