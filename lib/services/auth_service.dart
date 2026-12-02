import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crypto/crypto.dart';
import '../security/user_data_repository.dart';

class AuthService {
  static const String usersKey = UserDataRepository.usersKey;
  static const String loggedUserKey = UserDataRepository.loggedUserKey;

  /// Incrementado a cada login/logout. Loads assíncronos comparam o valor
  /// antes e depois para descartar dados de uma sessão que já acabou.
  static final ValueNotifier<int> sessionEpoch = ValueNotifier<int>(0);

  static String _hashPassword(String password) {
    final bytes = utf8.encode(password);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  static Future<List<Map<String, dynamic>>> getAllUsers() =>
      UserDataRepository.instance.readUsers();

  static Future<void> _saveUsers(List<Map<String, dynamic>> users) =>
      UserDataRepository.instance.writeUsers(users);

  static Future<bool> register({
    required String name,
    required String email,
    required String password,
    String profileType = 'Pessoal',
  }) async {
    final users = await getAllUsers();
    if (users.any((u) => u['email'] == email)) {
      return false; // Já existe usuário com esse email
    }
    users.add({
      'name': name,
      'email': email,
      'passwordHash': _hashPassword(password),
      'profileType': profileType,
    });
    await _saveUsers(users);
    await _setLoggedUser(email);
    return true;
  }

  static Future<bool> login({
    required String email,
    required String password,
  }) async {
    final users = await getAllUsers();
    final user = users.firstWhere(
      (u) =>
          u['email'] == email && u['passwordHash'] == _hashPassword(password),
      orElse: () => {},
    );
    if (user.isEmpty) return false;
    await _setLoggedUser(email);
    return true;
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
    return users.firstWhere((u) => u['email'] == email, orElse: () => {});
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
