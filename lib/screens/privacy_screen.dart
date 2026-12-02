import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/financial_goal.dart';
import '../models/investment.dart';
import '../models/transaction.dart';
import '../models/user_profile.dart';
import '../security/privacy_policy.dart';
import '../security/security_service.dart';
import '../services/account_deletion_service.dart';
import '../services/session_service.dart';
import '../widgets/responsive.dart';
import 'welcome_screen.dart';

/// Configurações > Privacidade: resumo, política completa e exclusão.
class PrivacyScreen extends StatelessWidget {
  final AccountDeletionService? deletion;
  const PrivacyScreen({super.key, this.deletion});

  static const confirmWord = 'EXCLUIR';

  Future<void> _delete(BuildContext context) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final transactions = Provider.of<TransactionModel>(context, listen: false);
    final goals = Provider.of<FinancialGoalModel>(context, listen: false);
    final investments = Provider.of<InvestmentModel>(context, listen: false);
    final profile = Provider.of<UserProfile>(context, listen: false);

    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir conta e dados?'),
        content: const Text(
          'Isso apaga sua conta e todos os seus dados deste aparelho: '
          'transações, metas, contas, limites e configurações de segurança. '
          'Não pode ser desfeito.\n\n'
          'Arquivos que você já exportou ou compartilhou não são apagados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return;
    if (!await SecurityService.requireReauth(context,
        title: 'Confirme com a senha da conta', passwordOnly: true)) {
      return;
    }
    if (!context.mounted) return;
    final typed = await showDialog<bool>(
      context: context,
      builder: (_) => const _TypeToConfirmDialog(),
    );
    if (typed != true) return;

    try {
      await (deletion ?? AccountDeletionService()).deleteCurrentAccount();
      await SessionService.logout(
        transactions: transactions,
        goals: goals,
        investments: investments,
        profile: profile,
      );
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const WelcomeScreen()),
        (route) => false,
      );
      messenger.showSnackBar(
          const SnackBar(content: Text('Conta e dados excluídos.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Não foi possível excluir a conta. Tente novamente.'),
        backgroundColor: Colors.red,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacidade')),
      body: ResponsiveCenter(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const PrivacySummary(),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => showPrivacyPolicyDialog(context),
                child: const Text('Ver a Política de Privacidade completa'),
              ),
            ),
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: Colors.red),
              title: const Text('Excluir conta e dados',
                  style: TextStyle(color: Colors.red)),
              subtitle: const Text(
                  'Apaga sua conta e os dados deste aparelho. '
                  'Arquivos já exportados não são apagados.'),
              onTap: () => _delete(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeToConfirmDialog extends StatefulWidget {
  const _TypeToConfirmDialog();

  @override
  State<_TypeToConfirmDialog> createState() => _TypeToConfirmDialogState();
}

class _TypeToConfirmDialogState extends State<_TypeToConfirmDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _ctrl.text.trim() == PrivacyScreen.confirmWord;
    return AlertDialog(
      title: const Text('Última confirmação'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Digite EXCLUIR para apagar a conta e os dados.'),
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        TextButton(
          onPressed: ok ? () => Navigator.pop(context, true) : null,
          style: TextButton.styleFrom(foregroundColor: Colors.red),
          child: const Text('Excluir'),
        ),
      ],
    );
  }
}
