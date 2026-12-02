import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'home_shell.dart';
import 'onboarding/onboarding_flow.dart';
import '../finance/ledger.dart';
import '../models/transaction.dart';
import '../security/user_data_repository.dart';
import '../models/user_profile.dart';
import '../security/privacy_policy.dart';
import '../services/auth_service.dart';
import '../widgets/responsive.dart';
import '../theme/app_theme.dart';

class LoginScreen extends StatefulWidget {
  final bool isLogin;

  const LoginScreen({super.key, this.isLogin = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _consent = false;
  bool _obscurePassword = true;

  bool get _canSubmit => !_isLoading && (widget.isLogin || _consent);

  void _submit() {
    if (!_canSubmit) return;
    if (widget.isLogin) {
      _loginUser();
    } else {
      _saveUserData();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _saveUserData() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _isLoading = true;
    });
    try {
      final success = await AuthService.register(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        acceptedPolicyVersion: kPrivacyPolicyVersion,
      );
      if (!success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            appSnackBar(
              context,
              'Já existe uma conta com este e-mail. Quer entrar?',
              kind: AppFeedback.warning,
              action: SnackBarAction(
                label: 'Entrar',
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(
                      builder: (_) => const LoginScreen(isLogin: true)),
                ),
              ),
            ),
          );
        }
        return;
      }
      final user = await AuthService.getCurrentUser();
      if (user != null && mounted) {
        final userProfile = Provider.of<UserProfile>(context, listen: false);
        userProfile.updateProfile(
          name: user['name'] ?? '',
          email: user['email'] ?? '',
          profileType: user['profileType'] ?? 'Pessoal',
          avatarUrl: user['avatarUrl'] ?? '',
        );
        // Conta nova: saldo inicial e primeiro gasto (os dois puláveis).
        final transactions =
            Provider.of<TransactionModel>(context, listen: false);
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => OnboardingFlow(
              hooks: OnboardingHooks(
                saveInitialBalance: (v) => transactions.setOpeningBalance(
                    OpeningBalance(amount: v, date: DateTime.now())),
                markDone: () => UserDataRepository.instance
                    .writeUserJson('onboardingDone', true),
              ),
            ),
          ),
          (route) => false,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context, 'Não foi possível concluir. Tente novamente.',
              kind: AppFeedback.error),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loginUser() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _isLoading = true;
    });
    try {
      final success = await AuthService.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (!success) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            appSnackBar(context, 'E-mail ou senha incorretos.',
                kind: AppFeedback.error),
          );
        }
        return;
      }
      final user = await AuthService.getCurrentUser();
      if (user != null && mounted) {
        final userProfile = Provider.of<UserProfile>(context, listen: false);
        userProfile.updateProfile(
          name: user['name'] ?? '',
          email: user['email'] ?? '',
          profileType: user['profileType'] ?? 'Pessoal',
          avatarUrl: user['avatarUrl'] ?? '',
        );
        // Limpa a pilha (welcome + login) para o dashboard não mostrar "voltar".
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeShell()),
          (route) => false,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          appSnackBar(context, 'Não foi possível concluir. Tente novamente.',
              kind: AppFeedback.error),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isLogin ? 'Fazer Login' : 'Criar Conta'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ResponsiveCenter(
            maxWidth: 480,
            child: Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!widget.isLogin) ...[
                      TextFormField(
                        controller: _nameController,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        autofillHints: const [AutofillHints.name],
                        decoration: const InputDecoration(
                          labelText: 'Nome',
                          hintText: 'Como você quer ser chamado',
                        ),
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Por favor, digite seu nome';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: AppSpacing.lg),
                    ],
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'E-mail',
                        hintText: 'seu@email.com',
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Por favor, digite seu e-mail';
                        }
                        final emailRegex =
                            RegExp(r'^[\w.+-]+@([\w-]+\.)+[\w-]{2,}$');
                        if (!emailRegex.hasMatch(
                            AuthService.normalizeEmail(value))) {
                          return 'Por favor, digite um e-mail válido';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: [
                        widget.isLogin
                            ? AutofillHints.password
                            : AutofillHints.newPassword,
                      ],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Senha',
                        hintText: widget.isLogin
                            ? 'Digite sua senha'
                            : 'Mínimo de ${AuthService.minPasswordLength} caracteres',
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Mostrar senha'
                              : 'Ocultar senha',
                          icon: Icon(_obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Por favor, digite sua senha';
                        }
                        if (!widget.isLogin &&
                            value.length < AuthService.minPasswordLength) {
                          return 'A senha deve ter pelo menos '
                              '${AuthService.minPasswordLength} caracteres';
                        }
                        return null;
                      },
                    ),
                    if (!widget.isLogin) ...[
                      const SizedBox(height: AppSpacing.xl),
                      const PrivacySummary(),
                      const SizedBox(height: AppSpacing.sm),
                      ConsentCheckbox(
                        value: _consent,
                        onChanged: (v) => setState(() => _consent = v),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xxl),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _canSubmit ? _submit : null,
                        child: _isLoading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.38),
                                ),
                              )
                            : Text(widget.isLogin ? 'Entrar' : 'Criar Conta'),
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
