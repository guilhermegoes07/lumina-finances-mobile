import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../security/password_hasher.dart';
import '../security/user_data_repository.dart';

class AuthService {
  static const String usersKey = UserDataRepository.usersKey;
  static const String loggedUserKey = UserDataRepository.loggedUserKey;
  static const int minPasswordLength = 8;

  /// Incrementado a cada login/logout. Loads assíncronos comparam o valor
  /// antes e depois para descartar dados de uma sessão que já acabou.
  static final ValueNotifier<int> sessionEpoch = ValueNotifier<int>(0);

  static PasswordHasher hasher = const PasswordHasher();

  static UserDataRepository get _repo => UserDataRepository.instance;

  /// E-mail como comparado/cadastrado: sem espaços nas pontas e minúsculo.
  static String normalizeEmail(String email) => email.trim().toLowerCase();

  /// Registros completos (inclui o registro da senha). Uso interno/serviços.
  static Future<List<Map<String, dynamic>>> getAllUsers() => _repo.readUsers();

  static Future<void> _saveUsers(List<Map<String, dynamic>> users) =>
      _repo.writeUsers(users);

  /// Procura sem diferenciar maiúsculas; contas antigas guardam o e-mail cru
  /// (que também é a chave dos dados) e ele é preservado.
  static int _indexOf(List<Map<String, dynamic>> users, String email) {
    final n = normalizeEmail(email);
    return users.indexWhere(
        (u) => u['email'] is String && normalizeEmail(u['email']) == n);
  }

  static Map<String, dynamic> _public(Map<String, dynamic> u) =>
      Map<String, dynamic>.from(u)
        ..remove('password')
        ..remove('passwordHash');

  static Future<bool> register({
    required String name,
    required String email,
    required String password,
    String profileType = 'Pessoal',
    int? acceptedPolicyVersion,
  }) async {
    if (password.length < minPasswordLength) {
      throw ArgumentError.value(
          '***', 'password', 'mínimo de $minPasswordLength caracteres');
    }
    final normalized = normalizeEmail(email);
    final users = await getAllUsers();
    if (_indexOf(users, normalized) != -1) {
      return false; // Já existe usuário com esse email
    }
    users.add({
      'name': name.trim(),
      'email': normalized,
      'password': await hasher.hash(password),
      'profileType': profileType,
      if (acceptedPolicyVersion != null)
        'consent': {
          'policyVersion': acceptedPolicyVersion,
          'acceptedAt': DateTime.now().toIso8601String(),
        },
    });
    await _saveUsers(users);
    await _setLoggedUser(normalized);
    return true;
  }

  /// Confere a senha de um registro e, se ele estiver no formato antigo
  /// (embrulho sha256) ou com parâmetros velhos, regrava como Argon2id.
  static Future<bool> _checkPassword(
      List<Map<String, dynamic>> users, int i, String password) async {
    final record = users[i]['password'];
    if (record is! Map) return false;
    final rec = Map<String, dynamic>.from(record);
    if (!await hasher.verify(password, rec)) return false;
    if (hasher.needsRehash(rec)) {
      users[i]['password'] = await hasher.hash(password);
      await _saveUsers(users);
    }
    return true;
  }

  static Future<bool> login({
    required String email,
    required String password,
  }) async {
    final users = await getAllUsers();
    final i = _indexOf(users, email);
    if (i == -1) {
      // Mesmo custo de quando o usuário existe (não revela quais e-mails têm conta).
      await hasher.hash(password);
      return false;
    }
    if (!await _checkPassword(users, i, password)) return false;
    await _setLoggedUser(users[i]['email'] as String);
    return true;
  }

  /// Reautenticação do usuário logado (trocar PIN, exportar, excluir conta).
  static Future<bool> verifyCurrentPassword(String password) async {
    final email = await _repo.currentEmail();
    if (email == null) return false;
    final users = await getAllUsers();
    final i = users.indexWhere((u) => u['email'] == email);
    if (i == -1) return false;
    return _checkPassword(users, i, password);
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(loggedUserKey);
    sessionEpoch.value++;
  }

  static Future<Map<String, dynamic>?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(loggedUserKey);
    if (email == null) return null;
    final users = await getAllUsers();
    final u = users.firstWhere((u) => u['email'] == email, orElse: () => {});
    return _public(u);
  }

  /// Atualiza nome, tipo de perfil e avatar do usuário logado.
  static Future<void> updateCurrentUser({
    String? name,
    String? profileType,
    String? avatarUrl,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(loggedUserKey);
    if (email == null) return;
    final users = await getAllUsers();
    final i = users.indexWhere((u) => u['email'] == email);
    if (i == -1) return;
    if (name != null) users[i]['name'] = name;
    if (profileType != null) users[i]['profileType'] = profileType;
    if (avatarUrl != null) users[i]['avatarUrl'] = avatarUrl;
    await _saveUsers(users);
  }

  /// Registra o aceite da Política de Privacidade pelo usuário logado.
  static Future<void> recordConsent(int policyVersion) async {
    final email = await _repo.currentEmail();
    if (email == null) return;
    final users = await getAllUsers();
    final i = users.indexWhere((u) => u['email'] == email);
    if (i == -1) return;
    users[i]['consent'] = {
      'policyVersion': policyVersion,
      'acceptedAt': DateTime.now().toIso8601String(),
    };
    await _saveUsers(users);
  }

  /// Remove o registro do usuário (exclusão de conta). Retorna quantos
  /// usuários sobraram.
  static Future<int> removeUser(String email) async {
    final users = await getAllUsers();
    users.removeWhere((u) => u['email'] == email);
    await _saveUsers(users);
    return users.length;
  }

  static Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(loggedUserKey) != null;
  }

  static Future<void> _setLoggedUser(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(loggedUserKey, email);
    sessionEpoch.value++;
  }
}
