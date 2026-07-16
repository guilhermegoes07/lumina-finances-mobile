import 'package:supabase_flutter/supabase_flutter.dart';

/// Serviço de autenticação baseado no Supabase Auth.
///
/// A API estática (register/login/logout/getCurrentUser/isLoggedIn) foi mantida
/// idêntica à versão local anterior para não quebrar os pontos de uso espalhados
/// pelo app. O `name` e o `profileType` ficam guardados no user_metadata.
class AuthService {
  static SupabaseClient get _client => Supabase.instance.client;

  /// Cadastra um novo usuário. Retorna `true` em caso de sucesso.
  ///
  /// Observação: se a confirmação de email estiver ativada no projeto Supabase,
  /// o cadastro é criado mas a sessão só é iniciada após o usuário confirmar o
  /// email. Nesse caso `getCurrentUser` retornará null até a confirmação.
  static Future<bool> register({
    required String name,
    required String email,
    required String password,
    String profileType = 'Pessoal',
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {
          'name': name,
          'profileType': profileType,
        },
      );
      return response.user != null;
    } on AuthException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Faz login com email e senha. Retorna `true` em caso de sucesso.
  static Future<bool> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      return response.session != null;
    } on AuthException {
      return false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> logout() async {
    await _client.auth.signOut();
  }

  /// Retorna dados do usuário logado no mesmo formato usado no app antigo
  /// (`email`, `name`, `profileType`), ou null se não houver sessão.
  static Future<Map<String, dynamic>?> getCurrentUser() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final meta = user.userMetadata ?? {};
    return {
      'id': user.id,
      'email': user.email,
      'name': meta['name'] ?? '',
      'profileType': meta['profileType'] ?? 'Pessoal',
    };
  }

  /// Id do usuário logado (uuid) — usado como `user_id` nas tabelas.
  static String? get currentUserId => _client.auth.currentUser?.id;

  static Future<bool> isLoggedIn() async {
    return _client.auth.currentSession != null;
  }
}
