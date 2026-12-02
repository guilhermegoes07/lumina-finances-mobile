import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../widgets/opening_balance_dialog.dart';
import 'import/batch_entry_screen.dart';
import 'import/import_screen.dart';
import '../import/import_service.dart';
import 'import/import_history_screen.dart';
import '../models/bank_account_model.dart';
import '../models/app_settings.dart';
import '../models/user_profile.dart';
import 'spending_limits_screen.dart';
import 'financial_goals_screen.dart';
import 'bank_accounts_screen.dart';
import 'chat_support_screen.dart';
import '../models/transaction.dart';
import '../models/financial_goal.dart';
import '../services/auth_service.dart';
import '../services/pdf_service.dart';
import 'dart:io';
import '../security/app_lock_controller.dart';
import '../security/security_service.dart';
import '../security/security_settings_screen.dart';
import 'welcome_screen.dart';
import 'privacy_screen.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/responsive.dart';
import '../models/investment.dart';
import '../services/session_service.dart';
import '../widgets/user_avatar.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Future<void> _saveProfileData(String name, String email, String profileType, String avatarUrl) async {
    try {
      // Grava no mesmo registro que o login lê (antes ia para uma chave
      // que ninguém lia e o nome voltava ao reabrir o app).
      await AuthService.updateCurrentUser(
        name: name,
        profileType: profileType,
        avatarUrl: avatarUrl,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context, 'Não foi possível salvar o perfil.',
              kind: AppFeedback.error),
        );
      }
    }
  }
  
  /// Exportar Dados > PDF. Messenger capturado antes de qualquer await (o
  /// fluxo antigo usava o context de um sheet já fechado e o snackbar
  /// "Visualizar" nunca aparecia). O PDF é gerado no diretório temporário,
  /// lido para a memória e apagado na hora.
  Future<void> _exportPdf() async {
    final messenger = ScaffoldMessenger.of(context);
    final transactionModel =
        Provider.of<TransactionModel>(context, listen: false);
    final goalModel = Provider.of<FinancialGoalModel>(context, listen: false);

    final kind = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Escolha o tipo de relatório'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.receipt_long),
              title: const Text('Transações'),
              onTap: () => Navigator.pop(context, 'transactions'),
            ),
            ListTile(
              leading: const Icon(Icons.flag),
              title: const Text('Metas Financeiras'),
              onTap: () => Navigator.pop(context, 'goals'),
            ),
          ],
        ),
      ),
    );
    if (kind == null || !mounted) return;
    if (!await SecurityService.requireReauth(context,
        title: 'Exportar relatório')) {
      return;
    }

    messenger.showSnackBar(appSnackBar(context, 'Gerando PDF...',
        duration: const Duration(seconds: 2)));
    try {
      final File file = kind == 'transactions'
          ? await PdfService.generateTransactionsReport(
              transactions: transactionModel.transactions,
              balance: transactionModel.balance,
              totalIncome: transactionModel.totalIncome,
              totalExpenses: transactionModel.totalExpenses,
            )
          : await PdfService.generateGoalsReport(goals: goalModel.goals);
      final name = file.uri.pathSegments.last;
      final bytes = await file.readAsBytes();
      await file.delete();

      messenger.clearSnackBars();
      if (!mounted) return;
      messenger.showSnackBar(
        appSnackBar(
          context,
          'PDF gerado: $name',
          kind: AppFeedback.success,
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'Visualizar',
            onPressed: () => AppLockController.suspend(
              () => Printing.sharePdf(bytes: bytes, filename: name),
            ),
          ),
        ),
      );
    } catch (_) {
      messenger.clearSnackBars();
      if (!mounted) return;
      messenger.showSnackBar(
        appSnackBar(context, 'Não foi possível gerar o PDF.',
            kind: AppFeedback.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = Provider.of<AppSettings>(context);
    final userProfile = Provider.of<UserProfile>(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurações'),
      ),
      body: ResponsiveCenter(maxWidth: 720, child: ListView(
        children: [
          _SectionHeader('Conta'),
          // Informações de perfil
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                UserAvatar(name: userProfile.name, avatarUrl: userProfile.avatarUrl, radius: 30, fontSize: 24),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userProfile.name,
                        style: tt.titleMedium,
                      ),
                      Text(
                        userProfile.email,
                        style: tt.bodyMedium
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Editar perfil',
                  icon: const Icon(Icons.edit),
                  onPressed: () {
                    // Controladores para os campos de texto
                    final nameController = TextEditingController(text: userProfile.name);
                    final avatarController = TextEditingController(text: userProfile.avatarUrl);
                    
                    // Mostrar bottom sheet para edição de perfil
                    showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (context) => Padding(
                        padding: EdgeInsets.only(
                          bottom: MediaQuery.of(context).viewInsets.bottom,
                          top: 16,
                          left: 16,
                          right: 16,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Editar Perfil',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: nameController,
                              decoration: const InputDecoration(
                                labelText: 'Nome',
                                prefixIcon: Icon(Icons.person),
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: avatarController,
                              decoration: const InputDecoration(
                                labelText: 'URL do Avatar (opcional)',
                                prefixIcon: Icon(Icons.image),
                                hintText: 'https://example.com/avatar.jpg',
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () {
                                      final newName = nameController.text.trim();
                                      final newAvatarUrl = avatarController.text.trim();
                                      
                                      if (newAvatarUrl.isNotEmpty &&
                                          !UserAvatar.isValidUrl(newAvatarUrl)) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          appSnackBar(
                                            context,
                                            'Use um endereço de imagem que comece com https://',
                                            kind: AppFeedback.error,
                                          ),
                                        );
                                        return;
                                      }
                                      if (newName.isNotEmpty) {
                                        userProfile.updateProfile(
                                          name: newName,
                                          email: userProfile.email,
                                          profileType: userProfile.profileType,
                                          avatarUrl: newAvatarUrl,
                                        );
                                        
                                        // Salvar os dados atualizados
                                        _saveProfileData(newName, userProfile.email, userProfile.profileType, newAvatarUrl);
                                        
                                        // Fechar o modal
                                        Navigator.pop(context);
                                        
                                        // Mostrar mensagem de sucesso
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          appSnackBar(
                                            context,
                                            'Perfil atualizado com sucesso!',
                                            kind: AppFeedback.success,
                                            duration: const Duration(seconds: 2),
                                          ),
                                        );
                                      } else {
                                        // Mostrar erro se o nome estiver vazio
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          appSnackBar(
                                            context,
                                            'O nome não pode ficar vazio',
                                            kind: AppFeedback.error,
                                          ),
                                        );
                                      }
                                    },
                                    child: const Text('Salvar'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                OutlinedButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancelar'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          
          const Divider(),

          // Contas Bancárias
          ListTile(
            leading: const Icon(Icons.account_balance),
            title: const Text('Contas Bancárias'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const BankAccountsScreen(),
                ),
              );
            },
          ),
          
          // Saldo inicial com data
          ListTile(
            leading: const Icon(Icons.flag_circle_outlined),
            title: const Text('Saldo inicial'),
            subtitle: Text(openingBalanceSummary(
                Provider.of<TransactionModel>(context).openingBalance)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showOpeningBalanceDialog(context),
          ),

          // Histórico: importar extrato, lançar vários e importações
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Importar extrato'),
            subtitle: const Text('OFX, CSV, PDF ou foto, lido no aparelho'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => ImportScreen(
                      service: appImportService(),
                      photoPicker: appPhotoPicker)),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add),
            title: const Text('Lançar vários'),
            subtitle: const Text('Histórico de meses passados ou contas futuras'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BatchEntryScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('Importações'),
            subtitle: const Text('Ver e desfazer importações'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ImportHistoryScreen()),
            ),
          ),

          // Limites de Gastos
          ListTile(
            leading: const Icon(Icons.attach_money),
            title: const Text('Limites de Gastos'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              // Navegar para a tela de limites de gastos
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const SpendingLimitsScreen(),
                ),
              );
            },
          ),
          
          // Objetivos Financeiros
          ListTile(
            leading: const Icon(Icons.flag),
            title: const Text('Objetivos Financeiros'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const FinancialGoalsScreen(),
                ),
              );
            },
          ),
          
          // Exportar Dados
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: const Text('Exportar Dados'),
            subtitle: const Text('Gerar relatório em PDF'),
            onTap: _exportPdf,
          ),
          
          _SectionHeader('Preferências'),
          // Tema: Sistema / Claro / Escuro
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Theme.of(context).brightness == Brightness.dark
                          ? Icons.dark_mode
                          : Icons.light_mode,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Text('Tema', style: tt.bodyLarge),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text('Sistema'),
                        icon: Icon(Icons.brightness_auto),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text('Claro'),
                        icon: Icon(Icons.light_mode),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text('Escuro'),
                        icon: Icon(Icons.dark_mode),
                      ),
                    ],
                    selected: {appSettings.themeMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (sel) =>
                        appSettings.setThemeMode(sel.first),
                  ),
                ),
              ],
            ),
          ),

          // Notificações (ainda não implementadas)
          const SwitchListTile(
            secondary: Icon(Icons.notifications_outlined),
            title: Text('Notificações'),
            subtitle: Text('Em breve'),
            value: false,
            onChanged: null,
          ),

          _SectionHeader('Segurança'),
          // Segurança
          ListTile(
            leading: const Icon(Icons.security),
            title: const Text('Segurança'),
            subtitle: const Text('PIN, biometria e bloqueio do app'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const SecuritySettingsScreen()),
            ),
          ),
          
          // Privacidade
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Privacidade'),
            subtitle: const Text('Política e exclusão da conta'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PrivacyScreen()),
            ),
          ),
          
          _SectionHeader('Sobre'),
          // Ajuda e Suporte
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Ajuda e Suporte'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              showModalBottomSheet(
                context: context,
                builder: (context) => Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Ajuda e Suporte',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 16),
                      ListTile(
                        leading: const Icon(Icons.email_outlined),
                        title: const Text('Contato por Email'),
                        subtitle: const Text('suporte@luminafinances.com'),
                        onTap: () async {
                          Navigator.pop(context);
                          final Uri emailUri = Uri(
                            scheme: 'mailto',
                            path: 'suporte@luminafinances.com',
                            query: 'subject=Suporte Lumina Finances&body=Olá, preciso de ajuda com:',
                          );
                          
                          try {
                            if (await canLaunchUrl(emailUri)) {
                              await AppLockController.suspend(() => launchUrl(emailUri));
                            } else {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  appSnackBar(
                                    context,
                                    'Não foi possível abrir o cliente de email. Por favor, envie um email manualmente para suporte@luminafinances.com',
                                    kind: AppFeedback.warning,
                                    duration: const Duration(seconds: 5),
                                  ),
                                );
                              }
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                appSnackBar(
                                  context,
                                  'Não foi possível abrir o e-mail.',
                                  kind: AppFeedback.error,
                                ),
                              );
                            }
                          }
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.question_answer_outlined),
                        title: const Text('Perguntas Frequentes'),
                        onTap: () {
                          Navigator.pop(context);
                          // Exibir FAQs
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Perguntas Frequentes'),
                              content: const SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Como adicionar uma transação?',
                                      style: TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    Text('Toque no botão "+" na tela principal e preencha os detalhes da transação.'),
                                    SizedBox(height: 12),
                                    Text(
                                      'Como criar uma meta financeira?',
                                      style: TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    Text('Acesse a seção "Objetivos Financeiros" e toque no botão "+" para adicionar uma nova meta.'),
                                    SizedBox(height: 12),
                                    Text(
                                      'Posso exportar meus dados?',
                                      style: TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    Text('Sim. Em "Relatórios" > "Gerenciar Extrato" você salva ou compartilha suas transações, e em "Configurações" > "Exportar Dados" gera um relatório em PDF.'),
                                  ],
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Fechar'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.chat_outlined),
                        title: const Text('Chat com Suporte'),
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const ChatSupportScreen(),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          
          // Sobre o App
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text('Sobre o App'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: 'Lumina Finances',
                applicationVersion: '1.0.0',
                applicationIcon: Image.asset(
                  'resources/icon.png',
                  width: 48,
                  height: 48,
                ),
                applicationLegalese: '© 2023-2024 Lumina Team\nTodos os direitos reservados',
                children: [
                  const SizedBox(height: 16),
                  const Text(
                    'Lumina Finances é um aplicativo de gestão financeira pessoal que ajuda você a controlar suas finanças, definir metas e tomar decisões financeiras mais inteligentes.',
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Criado com Flutter e amor ❤️',
                    style: TextStyle(fontStyle: FontStyle.italic),
                  ),
                ],
              );
            },
          ),
          
          const Divider(),

          // Botão de Sair
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ElevatedButton.icon(
              onPressed: () => _confirmSignOut(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: cs.error,
                foregroundColor: cs.onError,
              ),
              icon: const Icon(Icons.logout),
              label: const Text('Sair'),
            ),
          ),
        ],
      )),
    );
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: const Text(
            'Você precisará entrar de novo com e-mail e senha para ver seus dados.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
                foregroundColor: Theme.of(dialogContext).colorScheme.error),
            child: const Text('Sair'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _signOut(context);
  }

  Future<void> _signOut(BuildContext context) async {
    // Captura tudo que depende do context antes do primeiro await.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navContext = navigator.context;
    try {
      // Encerra a sessão e limpa os dados de TODOS os models
      // (transações, metas, carteira e perfil).
      await SessionService.logout(
        transactions: Provider.of<TransactionModel>(context, listen: false),
        goals: Provider.of<FinancialGoalModel>(context, listen: false),
        investments: Provider.of<InvestmentModel>(context, listen: false),
        profile: Provider.of<UserProfile>(context, listen: false),
        accounts: Provider.of<BankAccountModel?>(context, listen: false),
      );

      // Forçar navegação para a tela de boas-vindas
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const WelcomeScreen()),
        (route) => false,
      );
    } catch (e) {
      messenger.showSnackBar(
        appSnackBar(navContext, 'Não foi possível sair. Tente novamente.',
            kind: AppFeedback.error),
      );
    }
  }
}

/// Cabeçalho de grupo da lista de configurações.
class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, AppSpacing.xs),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(color: cs.primary),
        ),
      ),
    );
  }
}
