import 'package:flutter/material.dart';

import '../../utils/money.dart';
import '../../widgets/responsive.dart';
import '../home_shell.dart';
import '../transaction_screen.dart';

/// Ganchos de persistência do onboarding (injetados para testar e para não
/// acoplar a tela ao armazenamento).
class OnboardingHooks {
  const OnboardingHooks({
    required this.saveInitialBalance,
    required this.markDone,
  });

  final Future<void> Function(double value) saveInitialBalance;
  final Future<void> Function() markDone;
}

/// Passos 3 (saldo inicial) e 4 (primeiro gasto), mostrados só para conta nova.
class OnboardingFlow extends StatefulWidget {
  const OnboardingFlow({super.key, required this.hooks});

  final OnboardingHooks hooks;

  @override
  State<OnboardingFlow> createState() => _OnboardingFlowState();
}

class _OnboardingFlowState extends State<OnboardingFlow> {
  final _formKey = GlobalKey<FormState>();
  final _valor = TextEditingController();
  bool _negativo = false;
  bool _salvando = false;

  @override
  void dispose() {
    _valor.dispose();
    super.dispose();
  }

  Future<void> _continuar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _salvando = true);
    final v = parseMoney(_valor.text) ?? 0;
    await widget.hooks.saveInitialBalance(_negativo ? -v : v);
    if (!mounted) return;
    setState(() => _salvando = false);
    _irParaPrimeiroGasto();
  }

  Future<void> _irParaPrimeiroGasto() async {
    final navigator = Navigator.of(context);
    final salvou = await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) => const TransactionScreen(
          initialType: 'expense',
          initialCategory: 'Alimentação',
          onboarding: true,
        ),
      ),
    );
    await _concluir(mostrarAviso: salvou == true);
  }

  Future<void> _concluir({bool mostrarAviso = false}) async {
    await widget.hooks.markDone();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeShell()),
      (_) => false,
    );
    if (mostrarAviso) {
      messenger.showSnackBar(const SnackBar(
        duration: Duration(seconds: 6),
        content: Text(
            'Pronto! Esse é o seu saldo de agora. Registre cada gasto para ele continuar batendo com o banco.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ResponsiveCenter(
              maxWidth: 480,
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Quanto você tem hoje?', style: text.headlineSmall),
                    const SizedBox(height: 8),
                    Text(
                      'Some o que está na conta e na carteira. Não precisa ser exato, dá para ajustar depois em Configurações.',
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _valor,
                      autofocus: true,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Saldo de hoje',
                        hintText: '0,00',
                        prefixText: r'R$ ',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          validateMoney(v, allowZero: true),
                      onFieldSubmitted: (_) => _continuar(),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _negativo,
                      onChanged: (v) => setState(() => _negativo = v ?? false),
                      title: const Text('Estou no negativo'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: _salvando ? null : _continuar,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text('Continuar'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _salvando ? null : _irParaPrimeiroGasto,
                      child: const Text('Pular por enquanto'),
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
