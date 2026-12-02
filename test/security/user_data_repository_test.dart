import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:lumina_finances/security/key_manager.dart';
import 'package:lumina_finances/security/user_data_repository.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    UserDataRepository.resetForTests();
  });

  test('readUserJson/writeUserJson por usuário, com a chave do e-mail original',
      () async {
    SharedPreferences.setMockInitialValues({'loggedUserEmail': 'Ana@X.dev'});
    final repo = UserDataRepository.instance;
    await repo.writeUsers([
      {'email': 'Ana@X.dev', 'name': 'Ana'}
    ]);
    expect(await repo.writeUserJson('initialBalance', 1234.5), isTrue);
    expect(await repo.readUserJson('initialBalance'), 1234.5);
    expect((await repo.store).keys, contains('initialBalance_Ana@X.dev'));
    expect(() => repo.readUserJson('saldo_inicial'), throwsArgumentError);
  });

  test('sem login, leitura vazia e escrita recusada', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = UserDataRepository.instance;
    expect(await repo.readUserJson('initialBalance'), isNull);
    expect(await repo.writeUserJson('initialBalance', 1), isFalse);
    expect(await repo.readUserList('transactions'), isEmpty);
  });

  test('DEK perdida com dados cifrados: limpa, avisa e não trava', () async {
    SharedPreferences.setMockInitialValues({'loggedUserEmail': 'a@x.dev'});
    final repo = UserDataRepository.instance;
    await repo.writeUsers([
      {'email': 'a@x.dev'}
    ]);
    await repo.writeList('transactions_a@x.dev', ['1']);
    // Keychain/Keystore apagado (restauração em outro aparelho, por exemplo)
    await KeyManager().delete();
    UserDataRepository.resetForTests();

    final prefs = await SharedPreferences.getInstance();
    final again = UserDataRepository.instance;
    expect(await again.readList('transactions_a@x.dev'), isNull);
    expect(prefs.getKeys().where((k) => k.startsWith('enc.')), isEmpty);
    expect(prefs.getBool(UserDataRepository.dataLostFlag), isTrue);
    expect(prefs.getString('loggedUserEmail'), isNull);
    // e segue funcionando com a DEK nova
    await again.writeList('x', ['y']);
    expect(await again.readList('x'), ['y']);
  });
}
