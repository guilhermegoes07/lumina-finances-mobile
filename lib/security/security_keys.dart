/// Nomes das chaves de segurança por usuário no armazenamento seguro do
/// sistema (Keychain/Keystore) e nas preferências em claro.
class SecurityKeys {
  /// Verificador Argon2id do PIN (JSON).
  static String pin(String email) => 'pin.$email';
  static String pinAttempts(String email) => 'pin.$email.attempts';
  static String pinLockUntil(String email) => 'pin.$email.lockUntil';

  /// Biometria ligada ('1').
  static String biometric(String email) => 'bio.$email';

  /// Aviso único "Configure seu PIN novamente" (PIN legado descartado).
  static String pinResetNotice(String email) =>
      'security.pinResetNotice_$email';

  /// Tempo de tolerância em segundo plano antes de bloquear (prefs, em claro).
  static const graceSeconds = 'security.graceSeconds';

  /// Todas as chaves do armazenamento seguro de um usuário.
  static List<String> allSecureFor(String email) =>
      [pin(email), pinAttempts(email), pinLockUntil(email), biometric(email)];
}
