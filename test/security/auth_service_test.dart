import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/security/user_data_repository.dart';
import 'package:lumina_finances/services/auth_service.dart';

import '../helpers/seed.dart';

String _sha(String s) => sha256.convert(utf8.encode(s)).toString();

Future<Map<String, dynamic>> _rawUser(String email) async =>
    (await UserDataRepository.instance.readUsers())
        .firstWhere((u) => u['email'] == email);

void main() {
  test('cadastro normaliza o e-mail, guarda Argon2id e recusa duplicado',
      () async {
    await seedLegacyPrefs({});
    expect(
        await AuthService.register(
            name: 'Ana', email: '  Ana@X.Dev ', password: 'segredo123'),
        isTrue);
    final u = await _rawUser('ana@x.dev');
    expect(u.containsKey('passwordHash'), isFalse);
    expect(u['password']['alg'], 'argon2id');
    expect(jsonEncode(u), isNot(contains('segredo123')));
    expect(
        await AuthService.register(
            name: 'Outra', email: 'ANA@x.dev', password: 'segredo123'),
        isFalse);
    expect(() => AuthService.register(name: 'B', email: 'b@x.dev', password: '1234567'),
        throwsArgumentError);
  });

  test('getCurrentUser não expõe o registro da senha', () async {
    await seedLegacyPrefs({});
    await AuthService.register(name: 'Ana', email: 'a@x.dev', password: 'segredo123');
    final u = (await AuthService.getCurrentUser())!;
    expect(u['email'], 'a@x.dev');
    expect(u['name'], 'Ana');
    expect(u.containsKey('password'), isFalse);
    expect(u.containsKey('passwordHash'), isFalse);
  });

  test('usuário legado (sha256, e-mail com maiúsculas): login sem diferenciar '
      'caixa, mantém a chave original e regrava como Argon2id', () async {
    await seedLegacyPrefs({
      'users': jsonEncode([
        {'name': 'Ana', 'email': 'Ana@X.dev', 'passwordHash': _sha('antiga'), 'profileType': 'Pessoal'}
      ]),
      'transactions_Ana@X.dev': ['{"id":1,"title":"t","amount":1.0,"date":"2026-01-01","category":"Outros","type":"expense","isRecurring":0,"recurrenceFrequency":"monthly","description":""}'],
    });
    expect((await _rawUser('Ana@X.dev'))['password']['alg'], 'argon2id-wrap-sha256');

    expect(await AuthService.login(email: 'ana@x.dev', password: 'errada'), isFalse);
    expect(await AuthService.login(email: ' ana@x.DEV ', password: 'antiga'), isTrue);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('loggedUserEmail'), 'Ana@X.dev');
    expect(await UserDataRepository.instance.readUserList('transactions'), hasLength(1));
    expect((await _rawUser('Ana@X.dev'))['password']['alg'], 'argon2id');

    await AuthService.logout();
    expect(await AuthService.login(email: 'Ana@X.dev', password: 'antiga'), isTrue);
    expect(await AuthService.verifyCurrentPassword('antiga'), isTrue);
    expect(await AuthService.verifyCurrentPassword('errada'), isFalse);
  });

  test('consentimento gravado no cadastro com versão e data', () async {
    await seedLegacyPrefs({});
    await AuthService.register(
        name: 'Ana', email: 'a@x.dev', password: 'segredo123', acceptedPolicyVersion: 1);
    final c = (await AuthService.getCurrentUser())!['consent'] as Map;
    expect(c['policyVersion'], 1);
    expect(DateTime.parse(c['acceptedAt'] as String).isBefore(DateTime.now().add(const Duration(seconds: 1))), isTrue);
  });
}
