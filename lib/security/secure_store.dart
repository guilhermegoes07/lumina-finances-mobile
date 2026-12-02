import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Falha ao decifrar um valor (blob adulterado, chave trocada ou DEK errada).
class SecureStoreException implements Exception {
  final String key;
  const SecureStoreException(this.key);
  @override
  String toString() => 'SecureStoreException($key)';
}

/// Armazenamento cifrado em repouso sobre o SharedPreferences.
///
/// Cada valor vai para `enc.<chave>` como
/// base64(versão 1B | nonce 12B | ciphertext | tag 16B), AES-256-GCM com a DEK
/// e AAD = nome lógico da chave (um blob copiado para outra chave não abre).
class SecureStore {
  static const prefix = 'enc.';
  static const _version = 1;
  static const _nonceLength = 12;
  static const _macLength = 16;

  final SharedPreferences prefs;
  final SecretKey _key;
  final AesGcm _cipher = AesGcm.with256bits();

  SecureStore(this.prefs, this._key);

  static String storageKey(String key) => '$prefix$key';

  bool containsKey(String key) => prefs.containsKey(storageKey(key));

  /// Chaves lógicas (sem o prefixo `enc.`) existentes.
  Iterable<String> get keys => prefs
      .getKeys()
      .where((k) => k.startsWith(prefix))
      .map((k) => k.substring(prefix.length));

  Future<String> encrypt(String key, String plain) async {
    final box = await _cipher.encrypt(
      utf8.encode(plain),
      secretKey: _key,
      nonce: _cipher.newNonce(),
      aad: utf8.encode(key),
    );
    final out = BytesBuilder(copy: false)
      ..addByte(_version)
      ..add(box.nonce)
      ..add(box.cipherText)
      ..add(box.mac.bytes);
    return base64Encode(out.toBytes());
  }

  Future<String> decrypt(String key, String blob) async {
    try {
      final bytes = base64Decode(blob);
      if (bytes.length < 1 + _nonceLength + _macLength ||
          bytes[0] != _version) {
        throw SecureStoreException(key);
      }
      final nonce = bytes.sublist(1, 1 + _nonceLength);
      final cipherText =
          bytes.sublist(1 + _nonceLength, bytes.length - _macLength);
      final mac = Mac(bytes.sublist(bytes.length - _macLength));
      final clear = await _cipher.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: mac),
        secretKey: _key,
        aad: utf8.encode(key),
      );
      return utf8.decode(clear);
    } on SecureStoreException {
      rethrow;
    } catch (_) {
      throw SecureStoreException(key);
    }
  }

  Future<String?> readString(String key) async {
    final blob = prefs.getString(storageKey(key));
    if (blob == null) return null;
    return decrypt(key, blob);
  }

  Future<void> writeString(String key, String value) async {
    await prefs.setString(storageKey(key), await encrypt(key, value));
  }

  Future<List<String>?> readList(String key) async {
    final s = await readString(key);
    if (s == null) return null;
    final decoded = jsonDecode(s);
    if (decoded is! List) throw SecureStoreException(key);
    return decoded.map((e) => e as String).toList();
  }

  Future<void> writeList(String key, List<String> value) =>
      writeString(key, jsonEncode(value));

  Future<Object?> readJson(String key) async {
    final s = await readString(key);
    return s == null ? null : jsonDecode(s);
  }

  Future<void> writeJson(String key, Object? value) =>
      writeString(key, jsonEncode(value));

  Future<void> remove(String key) => prefs.remove(storageKey(key));

  /// Apaga todas as chaves `<nome>_<email>` do usuário. O nome lógico nunca
  /// tem `_`, então `transactions_b_a@x.dev` (e-mail `b_a@x.dev`) não casa
  /// com o usuário `a@x.dev`.
  Future<void> removeAllForUser(String email) async {
    final suffix = '_$email';
    for (final k in keys.toList()) {
      if (!k.endsWith(suffix)) continue;
      final name = k.substring(0, k.length - suffix.length);
      if (name.isEmpty || name.contains('_')) continue;
      await remove(k);
    }
  }

  /// Apaga todas as chaves cifradas (DEK perdida ou último usuário excluído).
  Future<void> removeAll() async {
    for (final k in keys.toList()) {
      await remove(k);
    }
  }
}
