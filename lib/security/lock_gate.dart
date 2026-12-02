import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_lock_controller.dart';
import 'lock_screen.dart';
import 'privacy_policy.dart';

export 'lock_screen.dart' show LockScreenKeys;

class LockGateKeys {
  static const privacyCover = Key('lock.privacyCover');
  static const consent = Key('lock.consent');
}

/// Fica no `MaterialApp.builder`, acima do Navigator do app.
///
/// Bloqueado: o app continua montado (estado preservado) mas invisível,
/// sem semântica, sem foco e sem animações; a tela de bloqueio roda num
/// Navigator próprio. A capa de privacidade cobre tudo no app switcher.
class LockGate extends StatelessWidget {
  final Widget child;

  /// "Sair da conta" na tela de consentimento.
  final Future<void> Function(BuildContext context)? onSignOut;

  const LockGate({super.key, required this.child, this.onSignOut});

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AppLockController>();
    _showNotices(c);
    final hideApp = c.locked || c.consentRequired;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: hideApp,
          child: ExcludeSemantics(
            excluding: hideApp,
            child: TickerMode(
              enabled: !hideApp,
              child: Visibility(
                visible: !hideApp,
                maintainState: true,
                child: child,
              ),
            ),
          ),
        ),
        if (c.locked)
          _OwnNavigator(
            key: ValueKey('lock-${c.lockGeneration}'),
            child: LockScreen(controller: c),
          )
        else if (c.consentRequired)
          _OwnNavigator(
            key: LockGateKeys.consent,
            child: _ConsentScreen(controller: c, onSignOut: onSignOut),
          ),
        if (c.privacyCover) const _PrivacyCover(key: LockGateKeys.privacyCover),
      ],
    );
  }

  void _showNotices(AppLockController c) {
    if (c.locked || c.consentRequired) return;
    final notices = c.takePendingNotices();
    if (notices.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final m = appMessengerKey.currentState;
      if (m == null) return;
      for (final n in notices) {
        m.showSnackBar(
            SnackBar(content: Text(n), duration: const Duration(seconds: 8)));
      }
    });
  }
}

class _OwnNavigator extends StatelessWidget {
  final Widget child;
  const _OwnNavigator({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return HeroControllerScope.none(
      child: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => child),
      ),
    );
  }
}

class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.account_balance, size: 64, color: theme.primaryColor),
            const SizedBox(height: 12),
            Text('Lumina Finances',
                textDirection: TextDirection.ltr,
                style: theme.textTheme.titleLarge),
          ],
        ),
      ),
    );
  }
}

/// Consentimento pedido a quem já tinha conta (ou quando a versão do texto
/// muda). Segura o app até aceitar; a alternativa é sair da conta.
class _ConsentScreen extends StatefulWidget {
  final AppLockController controller;
  final Future<void> Function(BuildContext context)? onSignOut;
  const _ConsentScreen({required this.controller, this.onSignOut});

  @override
  State<_ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends State<_ConsentScreen> {
  bool _checked = false;
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await widget.controller.auth.acceptConsent();
      await widget.controller.refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Antes de continuar',
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 16),
                    const PrivacySummary(),
                    const SizedBox(height: 16),
                    ConsentCheckbox(
                      value: _checked,
                      onChanged: (v) => setState(() => _checked = v),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _checked && !_busy ? _accept : null,
                        child: const Text('Aceitar e continuar'),
                      ),
                    ),
                    if (widget.onSignOut != null)
                      Center(
                        child: TextButton(
                          onPressed:
                              _busy ? null : () => widget.onSignOut!(context),
                          child: const Text('Sair da conta'),
                        ),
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
