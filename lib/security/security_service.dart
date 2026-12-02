import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/biometric_auth_service.dart';
import 'app_lock_controller.dart';
import 'key_manager.dart';
import 'pin_service.dart';
import 'privacy_policy.dart';
import 'security_keys.dart';
import 'user_data_repository.dart';

/// Serviços reais por trás do bloqueio: PIN, biometria, senha da conta,
/// tolerância e consentimento do usuário logado.
class SecurityService implements LockAuthenticator {
  static SecurityService instance = SecurityService();

  /// Opções de "Bloquear depois de" em Segurança (segundos).
  static const graceOptions = <int, String>{
    0: 'Imediatamente',
    30: '30 segundos',
    60: '1 minuto',
    300: '5 minutos',
  };
  static const defaultGraceSeconds = 30;

  final PinService pins;
  final FlutterSecureStorage storage;
  final Future<bool> Function() _biometricPrompt;
  final Future<bool> Function() _biometricAvailable;

  SecurityService({
    PinService? pins,
    this.storage = secureStorage,
    Future<bool> Function()? biometricPrompt,
    Future<bool> Function()? biometricAvailable,
  })  : pins = pins ?? PinService(),
        _biometricPrompt = biometricPrompt ?? BiometricAuthService.authenticate,
        _biometricAvailable = biometricAvailable ??
            (() async =>
                await BiometricAuthService.isDeviceSupported() &&
                await BiometricAuthService.canCheckBiometrics());

  Future<String?> currentEmail() => UserDataRepository.instance.currentEmail();

  @override
  Future<bool> isLoggedIn() async => await currentEmail() != null;

  Future<bool> biometricEnabled([String? email]) async {
    final e = email ?? await currentEmail();
    if (e == null) return false;
    return await storage.read(key: SecurityKeys.biometric(e)) == '1';
  }

  Future<bool> biometricAvailable() => _biometricAvailable();

  /// Liga a biometria só depois de uma autenticação bem-sucedida no sensor.
  Future<bool> enableBiometric() async {
    final e = await currentEmail();
    if (e == null) return false;
    final ok = await _promptBiometric();
    if (!ok) return false;
    await storage.write(key: SecurityKeys.biometric(e), value: '1');
    await AppLockController.current?.refresh();
    return true;
  }

  /// Chame só depois de [requireReauth].
  Future<void> disableBiometric() async {
    final e = await currentEmail();
    if (e == null) return;
    await storage.delete(key: SecurityKeys.biometric(e));
    await AppLockController.current?.refresh();
  }

  Future<bool> pinConfigured() async {
    final e = await currentEmail();
    return e != null && await pins.isConfigured(e);
  }

  Future<bool> pinUsable() async {
    final e = await currentEmail();
    return e != null && await pins.isUsable(e);
  }

  Future<void> setPin(String pin) async {
    final e = await currentEmail();
    if (e == null) return;
    await pins.setPin(e, pin);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(SecurityKeys.pinResetNotice(e));
    await AppLockController.current?.refresh();
  }

  /// Chame só depois de [requireReauth].
  Future<void> removePin() async {
    final e = await currentEmail();
    if (e == null) return;
    await pins.removePin(e);
    await AppLockController.current?.refresh();
  }

  Future<int> graceSeconds() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getInt(SecurityKeys.graceSeconds) ?? defaultGraceSeconds;
    // Valor fora das opções (arquivo mexido) cai para o padrão.
    return graceOptions.containsKey(v) ? v : defaultGraceSeconds;
  }

  Future<void> setGraceSeconds(int seconds) async {
    if (!graceOptions.containsKey(seconds)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(SecurityKeys.graceSeconds, seconds);
    await AppLockController.current?.refresh();
  }

  Future<bool> _promptBiometric() {
    final c = AppLockController.current;
    return c == null ? _biometricPrompt() : c.runAuth(_biometricPrompt);
  }

  // ---- LockAuthenticator ----

  @override
  Future<bool> lockRequired() async {
    final e = await currentEmail();
    if (e == null) return false;
    return await pins.isConfigured(e) || await biometricEnabled(e);
  }

  @override
  Future<bool> consentRequired() async {
    final u = await AuthService.getCurrentUser();
    if (u == null || u['email'] == null) return false;
    final c = u['consent'];
    final v = c is Map ? c['policyVersion'] : null;
    return v is! int || v < kPrivacyPolicyVersion;
  }

  @override
  Future<void> acceptConsent() => AuthService.recordConsent(kPrivacyPolicyVersion);

  @override
  Future<Duration> grace() async => Duration(seconds: await graceSeconds());

  @override
  Future<LockOptions> options() async {
    final e = await currentEmail();
    if (e == null) return const LockOptions();
    final configured = await pins.isConfigured(e);
    final usable = configured && await pins.isUsable(e);
    return LockOptions(
      pinUsable: usable,
      pinDisabledByAttempts: configured && !usable,
      biometricEnabled: await biometricEnabled(e),
    );
  }

  @override
  Future<PinCheck> verifyPin(String pin) async {
    final e = await currentEmail();
    if (e == null) return const PinCheck(PinStatus.disabled);
    return pins.verify(e, pin);
  }

  @override
  Future<bool> verifyPassword(String password) =>
      AuthService.verifyCurrentPassword(password);

  @override
  Future<bool> authenticateBiometric() => _biometricPrompt();

  @override
  Future<List<String>> takeNotices() async {
    final prefs = await SharedPreferences.getInstance();
    final out = <String>[];
    if (prefs.getBool(UserDataRepository.dataLostFlag) == true) {
      out.add('Seus dados não podem ser lidos neste aparelho; '
          'importe um extrato.');
      await prefs.remove(UserDataRepository.dataLostFlag);
    }
    final e = await currentEmail();
    if (e != null && prefs.getBool(SecurityKeys.pinResetNotice(e)) == true) {
      out.add('Configure seu PIN novamente em Configurações > Segurança.');
      await prefs.remove(SecurityKeys.pinResetNotice(e));
    }
    return out;
  }

  /// Confirma que é o dono: PIN (se ativo) ou senha da conta. Para excluir a
  /// conta use [passwordOnly].
  static Future<bool> requireReauth(
    BuildContext context, {
    String title = 'Confirme que é você',
    bool passwordOnly = false,
  }) async {
    final svc = instance;
    final usePin = !passwordOnly && await svc.pinUsable();
    if (!context.mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReauthDialog(
        service: svc,
        title: title,
        startWithPin: usePin,
        allowPin: usePin,
      ),
    );
    return ok == true;
  }
}

class ReauthKeys {
  static const field = Key('reauth.field');
  static const confirm = Key('reauth.confirm');
}

class _ReauthDialog extends StatefulWidget {
  final SecurityService service;
  final String title;
  final bool startWithPin;
  final bool allowPin;
  const _ReauthDialog({
    required this.service,
    required this.title,
    required this.startWithPin,
    required this.allowPin,
  });

  @override
  State<_ReauthDialog> createState() => _ReauthDialogState();
}

class _ReauthDialogState extends State<_ReauthDialog> {
  final _ctrl = TextEditingController();
  late bool _pin = widget.startWithPin;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy || _ctrl.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    bool ok;
    String? err;
    if (_pin) {
      final r = await widget.service.verifyPin(_ctrl.text);
      ok = r.status == PinStatus.ok;
      switch (r.status) {
        case PinStatus.ok:
          break;
        case PinStatus.wrong:
          err = 'PIN incorreto.';
        case PinStatus.locked:
          err = 'Muitas tentativas. Use a senha da conta ou aguarde.';
        case PinStatus.disabled:
          err = 'PIN desativado. Use a senha da conta.';
          _pin = false;
      }
    } else {
      ok = await widget.service.verifyPassword(_ctrl.text);
      if (!ok) err = 'Senha incorreta.';
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    _ctrl.clear();
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_pin ? 'Digite seu PIN' : 'Digite a senha da conta'),
          const SizedBox(height: 12),
          TextField(
            key: ReauthKeys.field,
            controller: _ctrl,
            autofocus: true,
            obscureText: true,
            keyboardType: _pin ? TextInputType.number : TextInputType.text,
            maxLength: _pin ? 6 : null,
            inputFormatters:
                _pin ? [FilteringTextInputFormatter.digitsOnly] : null,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              counterText: '',
            ),
            onSubmitted: (_) => _confirm(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (_pin && widget.allowPin)
            TextButton(
              onPressed: () => setState(() {
                _pin = false;
                _error = null;
                _ctrl.clear();
              }),
              child: const Text('Usar a senha da conta'),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          key: ReauthKeys.confirm,
          onPressed: _busy ? null : _confirm,
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
