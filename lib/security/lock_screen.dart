import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'app_lock_controller.dart';
import 'pin_service.dart';

class LockScreenKeys {
  static const pinField = Key('lock.pin');
  static const passwordField = Key('lock.password');
  static const unlock = Key('lock.unlock');
}

/// Tela de desbloqueio: PIN, biometria (abre sozinha 1x por bloqueio) e
/// "Entrar com a senha da conta".
class LockScreen extends StatefulWidget {
  final AppLockController controller;
  const LockScreen({super.key, required this.controller});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  final _password = TextEditingController();
  LockOptions? _opts;
  bool _passwordMode = false;
  bool _busy = false;
  String? _error;

  AppLockController get c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pin.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final o = await c.auth.options();
    if (!mounted) return;
    setState(() {
      _opts = o;
      if (!o.pinUsable) _passwordMode = true;
      if (o.pinDisabledByAttempts) {
        _error = 'PIN desativado depois de muitas tentativas. '
            'Entre com a senha da conta.';
      }
    });
    if (o.biometricEnabled && !o.pinDisabledByAttempts && c.claimAutoBiometric()) {
      await _biometric();
    }
  }

  Future<void> _biometric() async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await c.runAuth(c.auth.authenticateBiometric);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) await c.unlock();
  }

  Future<void> _submitPin() async {
    final pin = _pin.text;
    if (!PinService.isValidPin(pin) || _busy) {
      setState(() => _error = 'O PIN tem 6 dígitos.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final r = await c.auth.verifyPin(pin);
    if (!mounted) return;
    _pin.clear();
    switch (r.status) {
      case PinStatus.ok:
        setState(() => _busy = false);
        await c.unlock();
        return;
      case PinStatus.wrong:
        _error = 'PIN incorreto.';
      case PinStatus.locked:
        final at = DateFormat('HH:mm:ss').format(r.lockedUntil!);
        _error = 'Muitas tentativas. Tente de novo às $at '
            'ou entre com a senha da conta.';
      case PinStatus.disabled:
        _passwordMode = true;
        _opts = LockOptions(
            pinUsable: false,
            pinDisabledByAttempts: true,
            biometricEnabled: _opts?.biometricEnabled ?? false);
        _error = 'PIN desativado depois de muitas tentativas. '
            'Entre com a senha da conta.';
    }
    setState(() => _busy = false);
  }

  Future<void> _submitPassword() async {
    if (_password.text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await c.auth.verifyPassword(_password.text);
    if (!mounted) return;
    _password.clear();
    setState(() => _busy = false);
    if (ok) {
      await c.unlock();
    } else {
      setState(() => _error = 'Senha incorreta.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _opts;
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: o == null
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.lock_outline,
                              size: 56, color: theme.colorScheme.primary),
                          const SizedBox(height: 12),
                          Text('Lumina Finances bloqueado',
                              style: theme.textTheme.titleLarge),
                          const SizedBox(height: 24),
                          if (!_passwordMode) ...[
                            Text('Digite seu PIN',
                                style: theme.textTheme.bodyLarge),
                            const SizedBox(height: 12),
                            TextField(
                              key: LockScreenKeys.pinField,
                              controller: _pin,
                              autofocus: true,
                              obscureText: true,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              maxLength: 6,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly
                              ],
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                              onSubmitted: (_) => _submitPin(),
                            ),
                          ] else ...[
                            Text('Senha da conta',
                                style: theme.textTheme.bodyLarge),
                            const SizedBox(height: 12),
                            TextField(
                              key: LockScreenKeys.passwordField,
                              controller: _password,
                              autofocus: true,
                              obscureText: true,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                              ),
                              onSubmitted: (_) => _submitPassword(),
                            ),
                          ],
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            Text(_error!,
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(color: theme.colorScheme.error)),
                          ],
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: ElevatedButton(
                              key: LockScreenKeys.unlock,
                              onPressed: _busy
                                  ? null
                                  : (_passwordMode
                                      ? _submitPassword
                                      : _submitPin),
                              child: const Text('Desbloquear'),
                            ),
                          ),
                          if (o.biometricEnabled && !o.pinDisabledByAttempts)
                            TextButton.icon(
                              onPressed: _busy ? null : _biometric,
                              icon: const Icon(Icons.fingerprint),
                              label: const Text('Usar biometria'),
                            ),
                          if (!_passwordMode)
                            TextButton(
                              onPressed: () => setState(() {
                                _passwordMode = true;
                                _error = null;
                              }),
                              child: const Text('Entrar com a senha da conta'),
                            )
                          else if (o.pinUsable)
                            TextButton(
                              onPressed: () => setState(() {
                                _passwordMode = false;
                                _error = null;
                              }),
                              child: const Text('Usar PIN'),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
