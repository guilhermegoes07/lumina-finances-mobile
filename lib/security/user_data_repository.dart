import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'key_manager.dart';
import 'secure_store.dart';

/// Ponto único de leitura/gravação dos dados do usuário, cifrados em repouso.
///
/// Substitui as cópias de `_getUserKey` + `prefs.get/setStringList` que
/// existiam em cada model/tela. As chaves lógicas continuam no formato
/// `<nome>_<email>` com o e-mail exatamente como foi cadastrado (instalações
/// antigas usam o e-mail cru como chave; ele é preservado).
class UserDataRepository {
  static const loggedUserKey = 'loggedUserEmail';
  static const usersKey = 'users';

  /// Marcado quando havia dados cifrados mas a DEK sumiu do Keychain/Keystore.
  static const dataLostFlag = 'security.dataLost';

  static UserDataRepository instance = UserDataRepository();

  @visibleForTesting
  static void resetForTests([KeyManager? keys]) =>
      instance = UserDataRepository(keys: keys);

  final KeyManager keys;
  Future<SecureStore>? _ready;

  UserDataRepository({KeyManager? keys}) : keys = keys ?? KeyManager();

  /// Store pronto (DEK carregada ou criada). Idempotente e seguro em paralelo.
  Future<SecureStore> get store => _ready ??= _init();

  Future<SecureStore> _init() async {
    final prefs = await SharedPreferences.getInstance();
    var key = await keys.load();
    if (key == null) {
      final hadEncrypted =
          prefs.getKeys().any((k) => k.startsWith(SecureStore.prefix));
      key = await keys.create();
      if (hadEncrypted) {
        // DEK perdida (restauração/backup do aparelho sem o Keystore, ou
        // Keychain apagado): o que está cifrado é ilegível. Limpa para o app
        // não travar e avisa o usuário na tela inicial.
        final dead = SecureStore(prefs, key);
        await dead.removeAll();
        await prefs.remove(loggedUserKey);
        await prefs.setBool(dataLostFlag, true);
      }
    }
    return SecureStore(prefs, key);
  }

  /// Apaga a DEK e cria outra (exclusão do último usuário: o que sobrou
  /// cifrado com a chave antiga fica irrecuperável).
  Future<void> rotateKey() async {
    final s = await store;
    await s.removeAll();
    await keys.delete();
    final key = await keys.create();
    _ready = Future.value(SecureStore(s.prefs, key));
  }

  // ---- chaves globais ----

  Future<List<String>?> readList(String key) async =>
      (await store).readList(key);
  Future<void> writeList(String key, List<String> value) async =>
      (await store).writeList(key, value);
  Future<Object?> readJson(String key) async => (await store).readJson(key);
  Future<void> writeJson(String key, Object? value) async =>
      (await store).writeJson(key, value);
  Future<void> remove(String key) async => (await store).remove(key);

  // ---- usuários ----

  Future<List<Map<String, dynamic>>> readUsers() async {
    final raw = await readJson(usersKey);
    if (raw is! List) return [];
    return raw.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
  }

  Future<void> writeUsers(List<Map<String, dynamic>> users) =>
      writeJson(usersKey, users);

  /// E-mail (como cadastrado) do usuário logado, se ele existir no registro.
  Future<String?> currentEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(loggedUserKey);
    if (email == null) return null;
    final users = await readUsers();
    return users.any((u) => u['email'] == email) ? email : null;
  }

  static void _checkName(String name) {
    if (name.isEmpty || name.contains('_')) {
      throw ArgumentError.value(name, 'name', 'não pode ser vazio nem ter "_"');
    }
  }

  /// Chave lógica `<nome>_<email>` do usuário logado (null sem login).
  Future<String?> userKey(String name) async {
    _checkName(name);
    final email = await currentEmail();
    return email == null ? null : '${name}_$email';
  }

  Future<List<String>> readUserList(String name) async {
    final key = await userKey(name);
    if (key == null) return [];
    return await readList(key) ?? [];
  }

  Future<bool> writeUserList(String name, List<String> value) async {
    final key = await userKey(name);
    if (key == null) return false;
    await writeList(key, value);
    return true;
  }

  /// Valor JSON por usuário, ex.: `readUserJson('initialBalance')`.
  Future<Object?> readUserJson(String name) async {
    final key = await userKey(name);
    if (key == null) return null;
    return readJson(key);
  }

  /// Grava valor JSON por usuário. Retorna false se não há usuário logado.
  Future<bool> writeUserJson(String name, Object? value) async {
    final key = await userKey(name);
    if (key == null) return false;
    await writeJson(key, value);
    return true;
  }

  Future<void> removeUserValue(String name) async {
    final key = await userKey(name);
    if (key != null) await remove(key);
  }

  Future<void> removeAllForUser(String email) async =>
      (await store).removeAllForUser(email);
}
