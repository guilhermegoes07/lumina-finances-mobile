import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'key_manager.dart';
import 'password_hasher.dart';
import 'security_keys.dart';

enum PinStatus { ok, wrong, locked, disabled }

class PinCheck {
  final PinStatus status;

  /// Até quando novas tentativas são recusadas (status [PinStatus.locked]).
  final DateTime? lockedUntil;
  const PinCheck(this.status, [this.lockedUntil]);
}

/// PIN de 6 dígitos para desbloquear o app.
///
/// Verificador Argon2id + salt, contador de tentativas e fim da espera ficam
/// no armazenamento seguro do sistema. Backoff: tentativas 1–4 livres; após a
/// 5ª falha 30 s, 6ª 1 min, 7ª 5 min, 8ª 15 min, 9ª 1 h; na 10ª o PIN é
/// desativado e só a senha da conta desbloqueia. Nenhum dado é apagado.
class PinService {
  static const maxAttempts = 10;
  static final _sixDigits = RegExp(r'^\d{6}$');

  final FlutterSecureStorage storage;
  final PasswordHasher hasher;
  final DateTime Function() _now;

  PinService({
    this.storage = secureStorage,
    this.hasher = const PasswordHasher(),
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  static bool isValidPin(String pin) => _sixDigits.hasMatch(pin);

  /// Espera imposta depois da [attempts]-ésima falha consecutiva.
  static Duration? delayAfter(int attempts) => switch (attempts) {
        5 => const Duration(seconds: 30),
        6 => const Duration(minutes: 1),
        7 => const Duration(minutes: 5),
        8 => const Duration(minutes: 15),
        9 => const Duration(hours: 1),
        _ => null,
      };

  Future<bool> isConfigured(String email) async =>
      (await storage.read(key: SecurityKeys.pin(email))) != null;

  /// Configurado e ainda não desativado por excesso de tentativas.
  Future<bool> isUsable(String email) async =>
      await isConfigured(email) && await _attempts(email) < maxAttempts;

  Future<int> _attempts(String email) async =>
      int.tryParse(await storage.read(key: SecurityKeys.pinAttempts(email)) ??
          '') ??
      0;

  Future<DateTime?> lockedUntil(String email) async {
    final v = await storage.read(key: SecurityKeys.pinLockUntil(email));
    final until = v == null ? null : DateTime.tryParse(v);
    if (until == null || !until.isAfter(_now())) return null;
    return until;
  }

  Future<void> setPin(String email, String pin) async {
    if (!isValidPin(pin)) {
      throw ArgumentError.value('***', 'pin', 'precisa ter 6 dígitos');
    }
    final record = await hasher.hash(pin);
    await storage.write(key: SecurityKeys.pin(email), value: jsonEncode(record));
    await _reset(email);
  }

  Future<void> removePin(String email) async {
    await storage.delete(key: SecurityKeys.pin(email));
    await _reset(email);
  }

  Future<void> _reset(String email) async {
    await storage.delete(key: SecurityKeys.pinAttempts(email));
    await storage.delete(key: SecurityKeys.pinLockUntil(email));
  }

  Future<PinCheck> verify(String email, String pin) async {
    final raw = await storage.read(key: SecurityKeys.pin(email));
    if (raw == null) return const PinCheck(PinStatus.disabled);
    var attempts = await _attempts(email);
    if (attempts >= maxAttempts) return const PinCheck(PinStatus.disabled);
    final until = await lockedUntil(email);
    if (until != null) return PinCheck(PinStatus.locked, until);

    Map<String, dynamic> record;
    try {
      record = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return const PinCheck(PinStatus.disabled);
    }
    if (isValidPin(pin) && await hasher.verify(pin, record)) {
      await _reset(email);
      return const PinCheck(PinStatus.ok);
    }

    attempts++;
    await storage.write(
        key: SecurityKeys.pinAttempts(email), value: attempts.toString());
    if (attempts >= maxAttempts) return const PinCheck(PinStatus.disabled);
    final delay = delayAfter(attempts);
    if (delay == null) return const PinCheck(PinStatus.wrong);
    final next = _now().add(delay);
    await storage.write(
        key: SecurityKeys.pinLockUntil(email), value: next.toIso8601String());
    return PinCheck(PinStatus.locked, next);
  }
}
