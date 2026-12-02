import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/dart.dart';

/// Hash de senha/PIN com Argon2id (OWASP: m=19 MiB, t=2, p=1), salt de
/// 16 bytes e saída de 32 bytes, calculado fora da thread de UI.
///
/// Registro gravado:
/// `{"alg":"argon2id","m":19456,"t":2,"p":1,"salt":b64,"hash":b64}`.
/// Senhas antigas (sha256 hex sem salt) são embrulhadas na migração como
/// `alg: "argon2id-wrap-sha256"` = Argon2id(sha256hex(senha)) e regravadas
/// como Argon2id(senha) no próximo login.
class PasswordHasher {
  static const algArgon2id = 'argon2id';
  static const algWrapSha256 = 'argon2id-wrap-sha256';
  static const defaultMemory = 19456;
  static const defaultIterations = 2;
  static const defaultParallelism = 1;
  static const _saltLength = 16;
  static const _hashLength = 32;

  /// Limites para não aceitar registro adulterado que trave o app.
  static const _maxMemory = 262144;
  static const _maxIterations = 10;

  final int memory;
  final int iterations;
  final int parallelism;

  /// false só em testes de widget (o relógio falso não espera Isolate).
  final bool useIsolate;

  const PasswordHasher({
    this.memory = defaultMemory,
    this.iterations = defaultIterations,
    this.parallelism = defaultParallelism,
    this.useIsolate = true,
  });

  static List<int> _salt() {
    final r = Random.secure();
    return List<int>.generate(_saltLength, (_) => r.nextInt(256));
  }

  static String sha256Hex(String s) =>
      crypto.sha256.convert(utf8.encode(s)).toString();

  Future<List<int>> _derive(
      String secret, List<int> salt, int m, int t, int p) {
    Future<List<int>> work() async {
      final algo = DartArgon2id(
        memory: m,
        iterations: t,
        parallelism: p,
        hashLength: _hashLength,
      );
      final key = await algo.deriveKeyFromPassword(
        password: secret,
        nonce: salt,
      );
      return key.extractBytes();
    }

    return useIsolate ? Isolate.run(work) : work();
  }

  Future<Map<String, Object>> _record(String alg, String secret) async {
    final salt = _salt();
    final hash = await _derive(secret, salt, memory, iterations, parallelism);
    return {
      'alg': alg,
      'm': memory,
      't': iterations,
      'p': parallelism,
      'salt': base64Encode(salt),
      'hash': base64Encode(hash),
    };
  }

  Future<Map<String, Object>> hash(String password) =>
      _record(algArgon2id, password);

  /// Embrulha um hash legado (sha256 hex) sem precisar da senha.
  Future<Map<String, Object>> wrapLegacySha256(String sha256hex) =>
      _record(algWrapSha256, sha256hex.toLowerCase());

  Future<bool> verify(String password, Map<String, dynamic> record) async {
    try {
      final alg = record['alg'];
      final m = record['m'], t = record['t'], p = record['p'];
      if (m is! int || t is! int || p is! int) return false;
      if (m < 8 * p || m > _maxMemory || t < 1 || t > _maxIterations) {
        return false;
      }
      if (p < 1 || p > 4) return false;
      final salt = base64Decode(record['salt'] as String);
      final expected = base64Decode(record['hash'] as String);
      if (salt.length < 8 || expected.length != _hashLength) return false;
      final String secret;
      if (alg == algArgon2id) {
        secret = password;
      } else if (alg == algWrapSha256) {
        secret = sha256Hex(password);
      } else {
        return false;
      }
      final actual = await _derive(secret, salt, m, t, p);
      return constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  /// true se o registro deve ser regravado (embrulho legado ou parâmetros
  /// diferentes dos atuais).
  bool needsRehash(Map<String, dynamic> record) =>
      record['alg'] != algArgon2id ||
      record['m'] != memory ||
      record['t'] != iterations ||
      record['p'] != parallelism;

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
