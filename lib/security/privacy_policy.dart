import 'package:flutter/material.dart';

/// Versão do texto de privacidade/consentimento. Subir quando o texto mudar
/// de forma relevante: quem aceitou uma versão anterior aceita de novo.
const int kPrivacyPolicyVersion = 1;

/// Bloco "Seus dados ficam com você" (cadastro, consentimento e Privacidade).
class PrivacySummary extends StatelessWidget {
  const PrivacySummary({super.key});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium;
    final bold = base?.copyWith(fontWeight: FontWeight.bold);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Seus dados ficam com você', style: bold),
        const SizedBox(height: 4),
        Text(
          'Suas transações, metas e contas ficam guardadas só neste aparelho, '
          'criptografadas. Não enviamos seus dados para nenhum servidor e não '
          'compartilhamos com ninguém.',
          style: base,
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            style: base,
            children: [
              TextSpan(text: 'Importante: ', style: bold),
              const TextSpan(
                text: 'não existe recuperação de senha. Se você esquecer a '
                    'senha ou desinstalar o app, os dados deste aparelho não '
                    'poderão ser recuperados. Para ter uma cópia, use '
                    'Relatórios > Gerenciar Extrato (o arquivo exportado não '
                    'é criptografado).',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Política de Privacidade completa (diálogo aberto pelo link do cadastro,
/// pelo consentimento e por Configurações > Privacidade).
Future<void> showPrivacyPolicyDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Política de Privacidade'),
      content: const SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            PrivacySummary(),
            SizedBox(height: 12),
            Text(
              'Bloqueio: em Configurações > Segurança você pode exigir PIN ou '
              'biometria para abrir o app. Depois de muitas tentativas erradas '
              'de PIN, só a senha da conta desbloqueia.\n\n'
              'Exclusão: em Configurações > Privacidade > "Excluir conta e '
              'dados" você apaga sua conta e todos os seus dados deste '
              'aparelho. Arquivos que você já exportou ou compartilhou não são '
              'apagados pelo app.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Entendi'),
        ),
      ],
    ),
  );
}

/// Checkbox "Li e concordo com a Política de Privacidade" (não vem marcado).
class ConsentCheckbox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const ConsentCheckbox({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final link = Theme.of(context).colorScheme.primary;
    return Row(
      children: [
        Checkbox(
          value: value,
          onChanged: (v) => onChanged(v ?? false),
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GestureDetector(
                onTap: () => onChanged(!value),
                child: const Text('Li e concordo com a '),
              ),
              InkWell(
                onTap: () => showPrivacyPolicyDialog(context),
                child: Text(
                  'Política de Privacidade',
                  style: TextStyle(
                    color: link,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
