import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'home_shell.dart';
import '../models/user_profile.dart';
import '../security/privacy_policy.dart';
import '../services/auth_service.dart';
import '../widgets/responsive.dart';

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
            SnackBar(
              content: const Text(
                  'Já existe uma conta com este e-mail. Quer entrar?'),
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
        // Limpa a pilha (welcome + login) para o dashboard não mostrar "voltar".
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeShell()),
          (route) => false,
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Não foi possível concluir. Tente novamente.')),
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
            const SnackBar(content: Text('E-mail ou senha incorretos.')),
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
          const SnackBar(
              content: Text('Não foi possível concluir. Tente novamente.')),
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
          padding: const EdgeInsets.all(24.0),
          child: ResponsiveCenter(
            maxWidth: 480,
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!widget.isLogin) ...[
                    const Text(
                      'Nome',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _nameController,
                      decoration: const InputDecoration(
                        hintText: 'Como você quer ser chamado',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Por favor, digite seu nome';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  const Text(
                    'E-mail',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      hintText: 'seu@email.com',
                      border: OutlineInputBorder(),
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
                  const SizedBox(height: 16),
                  const Text(
                    'Senha',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: true,
                    decoration: InputDecoration(
                      hintText: widget.isLogin
                          ? 'Digite sua senha'
                          : 'Mínimo de ${AuthService.minPasswordLength} caracteres',
                      border: const OutlineInputBorder(),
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
                    const SizedBox(height: 24),
                    const PrivacySummary(),
                    const SizedBox(height: 8),
                    ConsentCheckbox(
                      value: _consent,
                      onChanged: (v) => setState(() => _consent = v),
                    ),
                  ],
                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: _isLoading || (!widget.isLogin && !_consent)
                          ? null
                          : () {
                              if (widget.isLogin) {
                                _loginUser();
                              } else {
                                _saveUserData();
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const CircularProgressIndicator()
                          : Text(
                              widget.isLogin ? 'Entrar' : 'Criar Conta',
                              style: const TextStyle(fontSize: 16),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
