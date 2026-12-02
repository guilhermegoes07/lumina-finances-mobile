import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'home_shell.dart';
import '../models/user_profile.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _isLoading = true;
  bool _hasAccount = false;

  @override
  void initState() {
    super.initState();
    _checkExistingAccount();
  }

  Future<void> _checkExistingAccount() async {
    final loggedIn = await AuthService.isLoggedIn();
    setState(() {
      _hasAccount = loggedIn;
      _isLoading = false;
    });
    if (loggedIn) {
      _loadUserProfile();
    }
  }

  Future<void> _loadUserProfile() async {
    final user = await AuthService.getCurrentUser();
    if (user != null && user['email'] != null) {
      final userProfile = Provider.of<UserProfile>(context, listen: false);
      userProfile.updateProfile(
        name: user['name'] ?? '',
        email: user['email'] ?? '',
        profileType: user['profileType'] ?? 'Pessoal',
          avatarUrl: user['avatarUrl'] ?? '',
      );
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeShell()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Logo e nome do app
                  Icon(
                    Icons.account_balance,
                    size: 80,
                    color: cs.primary,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    'Lumina Finances',
                    style: tt.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Hora de organizar suas finanças de forma clara!',
                    textAlign: TextAlign.center,
                    style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.xxxl + AppSpacing.lg),

                  // Botões
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const LoginScreen()),
                        );
                      },
                      child: const Text('Criar Conta'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const LoginScreen(isLogin: true)),
                        );
                      },
                      child: const Text('Já tem uma conta? Fazer login'),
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
