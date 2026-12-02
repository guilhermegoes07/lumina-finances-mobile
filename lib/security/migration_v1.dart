import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'key_manager.dart';
import 'password_hasher.dart';
import 'secure_store.dart';
import 'security_keys.dart';

/// Migração única dos dados em texto puro (SharedPreferences) para o
/// [SecureStore] cifrado.
///
/// Para cada chave: cifra → grava `enc.*` → relê, decifra e compara → só
/// então apaga o texto puro. Se o app morrer no meio, a próxima abertura
/// refaz o que faltou (o texto puro é a fonte da verdade até ser apagado) e
/// a versão só é marcada no fim.
class MigrationV1 {
  static const versionKey = 'security.migrationVersion';
  static const version = 1;

  static const _userPrefixes = [
    'transactions',
    'goals',
    'investments',
    'bankAccounts',
    'spendingLimits',
    'userProfile',
  ];

  /// Chaves de dados que vão para o store cifrado.
  static bool isDataKey(String k) =>
      k == 'users' ||
      k == 'spendingLimits' ||
      _userPrefixes.any((p) => k.startsWith('${p}_'));

  static final _pinHash = RegExp(r'^pref_(.+)_pinHash$');
  static final _pinEnabled = RegExp(r'^pref_(.+)_pinEnabled$');
  static final _bio = RegExp(r'^pref_(.+)_biometricEnabled$');

  static Future<void> run({
    required SharedPreferences prefs,
    required SecureStore store,
    FlutterSecureStorage secure = secureStorage,
    PasswordHasher hasher = const PasswordHasher(),
    @visibleForTesting void Function(String key)? debugAfterEncryptedWrite,
  }) async {
    if ((prefs.getInt(versionKey) ?? 0) >= version) return;

    for (final k in prefs.getKeys().where(isDataKey).toList()) {
      final value = prefs.get(k);
      final String plain;
      if (value is List) {
        plain = jsonEncode(value.map((e) => e.toString()).toList());
      } else if (value is String) {
        plain = value;
      } else {
        plain = jsonEncode(value);
      }
      final existing = await _tryRead(store, k);
      if (existing != plain) {
        await store.writeString(k, plain);
        debugAfterEncryptedWrite?.call(k);
        if (await _tryRead(store, k) != plain) {
          throw StateError('verificação da cópia cifrada falhou: $k');
        }
      }
      await prefs.remove(k);
    }

    // PIN legado (sha256 de 4 dígitos, sem limite de tentativas): descartado.
    for (final k in prefs.getKeys().toList()) {
      final m = _pinHash.firstMatch(k);
      if (m != null) {
        final had = (prefs.getString(k) ?? '').isNotEmpty;
        if (had) await prefs.setBool(SecurityKeys.pinResetNotice(m[1]!), true);
        await prefs.remove(k);
        continue;
      }
      if (_pinEnabled.hasMatch(k)) {
        await prefs.remove(k);
        continue;
      }
      final b = _bio.firstMatch(k);
      if (b != null) {
        if (prefs.getBool(k) == true) {
          await secure.write(key: SecurityKeys.biometric(b[1]!), value: '1');
        }
        await prefs.remove(k);
      }
    }

    await wrapLegacyPasswords(store, hasher);

    await prefs.setInt(versionKey, version);
  }

  /// Troca `passwordHash` (sha256 hex sem salt) por um registro
  /// Argon2id(sha256hex) — o sha256 cru deixa de existir já no startup.
  static Future<void> wrapLegacyPasswords(
      SecureStore store, PasswordHasher hasher) async {
    final raw = await store.readJson('users');
    if (raw is! List) return;
    var changed = false;
    final users = <Map<String, dynamic>>[];
    for (final u in raw.whereType<Map>()) {
      final user = Map<String, dynamic>.from(u);
      final legacy = user.remove('passwordHash');
      if (legacy is String && user['password'] == null) {
        user['password'] = await hasher.wrapLegacySha256(legacy);
      }
      if (legacy != null) changed = true;
      users.add(user);
    }
    if (changed) await store.writeJson('users', users);
  }

  static Future<String?> _tryRead(SecureStore store, String k) async {
    try {
      return await store.readString(k);
    } on SecureStoreException {
      return null;
    }
  }
}
