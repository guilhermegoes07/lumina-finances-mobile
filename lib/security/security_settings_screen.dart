import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/responsive.dart';
import 'pin_service.dart';
import 'security_service.dart';

/// Configurações > Segurança: PIN, biometria e tempo até bloquear.
///
/// Os toggles refletem o estado gravado (antes eram recriados como false a
/// cada rebuild). Desligar ou trocar exige reautenticação.
class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  SecurityService get _svc => SecurityService.instance;

  bool _loading = true;
  bool _pinConfigured = false;
  bool _pinUsable = false;
  bool _bio = false;
  int _grace = SecurityService.defaultGraceSeconds;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final configured = await _svc.pinConfigured();
    final usable = await _svc.pinUsable();
    final bio = await _svc.biometricEnabled();
    final grace = await _svc.graceSeconds();
    if (!mounted) return;
    setState(() {
      _pinConfigured = configured;
      _pinUsable = usable;
      _bio = bio;
      _grace = grace;
      _loading = false;
    });
  }

  void _toast(ScaffoldMessengerState m, String text) =>
      m.showSnackBar(SnackBar(content: Text(text)));

  /// Pede o PIN novo duas vezes. Navigator/messenger capturados antes de
  /// qualquer await (o fluxo antigo usava o context de um sheet já fechado).
  Future<void> _createPin() async {
    final messenger = ScaffoldMessenger.of(context);
    final first = await _askPin(context, 'Criar PIN',
        'Escolha 6 dígitos para desbloquear o app.', 'Continuar');
    if (first == null || !mounted) return;
    final second =
        await _askPin(context, 'Confirmar PIN', 'Digite o PIN de novo.', 'Salvar');
    if (second == null) return;
    if (second != first) {
      _toast(messenger, 'Os PINs não coincidem.');
      return;
    }
    await _svc.setPin(first);
    _toast(messenger, 'PIN configurado.');
    await _load();
  }

  Future<void> _togglePin(bool value) async {
    if (value) {
      await _createPin();
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    if (!await SecurityService.requireReauth(context)) return;
    await _svc.removePin();
    _toast(messenger, 'PIN desativado.');
    await _load();
  }

  Future<void> _changePin() async {
    if (!await SecurityService.requireReauth(context)) return;
    if (!mounted) return;
    await _createPin();
  }

  Future<void> _toggleBiometric(bool value) async {
    final messenger = ScaffoldMessenger.of(context);
    if (value) {
      if (!await _svc.biometricAvailable()) {
        _toast(messenger, 'Este aparelho não tem biometria disponível.');
        return;
      }
      final ok = await _svc.enableBiometric();
      _toast(messenger,
          ok ? 'Biometria ativada.' : 'Não foi possível confirmar a biometria.');
    } else {
      if (!await SecurityService.requireReauth(context)) return;
      await _svc.disableBiometric();
      _toast(messenger, 'Biometria desativada.');
    }
    await _load();
  }

  Future<void> _setGrace(int? seconds) async {
    if (seconds == null) return;
    await _svc.setGraceSeconds(seconds);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final lockOn = _pinConfigured || _bio;
    return Scaffold(
      appBar: AppBar(title: const Text('Segurança')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ResponsiveCenter(
              maxWidth: 720,
              child: ListView(
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.pin_outlined),
                    title: const Text('Bloqueio com PIN'),
                    subtitle: Text(_pinConfigured && !_pinUsable
                        ? 'Desativado depois de muitas tentativas. '
                            'Crie um PIN novo.'
                        : 'PIN de 6 dígitos para abrir o app'),
                    value: _pinConfigured,
                    onChanged: _togglePin,
                  ),
                  if (_pinConfigured)
                    ListTile(
                      leading: const Icon(Icons.password),
                      title: Text(_pinUsable ? 'Trocar PIN' : 'Criar PIN novo'),
                      onTap: _changePin,
                    ),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint),
                    title: const Text('Biometria'),
                    subtitle: const Text(
                        'Digital ou rosto; a senha da conta continua valendo'),
                    value: _bio,
                    onChanged: _toggleBiometric,
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.timer_outlined),
                    title: const Text('Bloquear depois de'),
                    subtitle: Text(lockOn
                        ? 'Tempo fora do app até pedir desbloqueio'
                        : 'Ative PIN ou biometria para usar o bloqueio'),
                    trailing: DropdownButton<int>(
                      value: _grace,
                      onChanged: lockOn ? _setGrace : null,
                      items: [
                        for (final e in SecurityService.graceOptions.entries)
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

Future<String?> _askPin(
    BuildContext context, String title, String message, String action) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PinDialog(title: title, message: message, action: action),
  );
}

class _PinDialog extends StatefulWidget {
  final String title;
  final String message;
  final String action;
  const _PinDialog(
      {required this.title, required this.message, required this.action});

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!PinService.isValidPin(_ctrl.text)) {
      setState(() => _error = 'O PIN precisa ter 6 dígitos.');
      return;
    }
    Navigator.of(context).pop(_ctrl.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.message),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}
