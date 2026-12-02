import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Instância única do armazenamento seguro do sistema (Keychain/Keystore).
///
/// - Android: AndroidOptions padrão (Keystore).
/// - iOS: disponível após o primeiro desbloqueio do aparelho, sem sincronizar.
/// - macOS: o app é assinado ad-hoc (sem DEVELOPMENT_TEAM), e o Keychain de
///   Data Protection exige entitlement de keychain-access-groups → erro
///   -34018. Por isso o Keychain legado (`usesDataProtectionKeychain: false`).
const FlutterSecureStorage secureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(),
  iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  mOptions: MacOsOptions(usesDataProtectionKeychain: false),
);

/// Guarda a DEK (chave de dados, AES-256) no armazenamento seguro do sistema.
class KeyManager {
  static const dekKey = 'lumina.dek.v1';

  final FlutterSecureStorage storage;
  KeyManager([this.storage = secureStorage]);

  Future<SecretKey?> load() async {
    final b64 = await storage.read(key: dekKey);
    if (b64 == null || b64.isEmpty) return null;
    final bytes = base64Decode(b64);
    if (bytes.length != 32) return null;
    return SecretKey(bytes);
  }

  Future<SecretKey> create() async {
    final key = await AesGcm.with256bits().newSecretKey();
    final bytes = await key.extractBytes();
    await storage.write(key: dekKey, value: base64Encode(bytes));
    return SecretKey(bytes);
  }

  Future<void> delete() => storage.delete(key: dekKey);
}
