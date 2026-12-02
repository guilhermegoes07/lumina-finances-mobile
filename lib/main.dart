import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'screens/welcome_screen.dart';
import 'models/app_settings.dart';
import 'models/user_profile.dart';
import 'models/transaction.dart';
import 'models/financial_goal.dart';
import 'models/investment.dart';
import 'services/database_service.dart';
import 'security/app_lock_controller.dart';
import 'security/lock_gate.dart';
import 'security/security_bootstrap.dart';
import 'security/security_service.dart';
import 'services/export_import_service.dart';
import 'services/session_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // AES-GCM nativo (cryptography_flutter) é registrado automaticamente pelo
  // plugin; FlutterCryptography.enable() está obsoleto na 2.3.x.

  // DEK + migração dos dados em claro para o armazenamento cifrado.
  try {
    await SecurityBootstrap.run();
  } catch (_) {
    // Sem armazenamento seguro não há como abrir os dados com segurança.
    runApp(const _StorageErrorApp());
    return;
  }

  // Extratos/PDFs que versões antigas deixavam em Documentos.
  unawaited(ExportImportService.cleanupOldExports());

  // Bloqueio: decide antes do primeiro frame se o app abre bloqueado.
  final lock = AppLockController(auth: SecurityService.instance);
  await lock.bootstrap();

  // Inicializar banco de dados
  await DatabaseService.initDatabase();

  // Carregar configurações
  final prefs = await SharedPreferences.getInstance();
  final isDarkMode = prefs.getBool('isDarkMode') ?? false;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) => AppSettings(isDarkMode: isDarkMode)),
        ChangeNotifierProvider(create: (_) => UserProfile()),
        ChangeNotifierProvider(create: (_) => TransactionModel()),
        ChangeNotifierProvider(create: (_) => FinancialGoalModel()),
        ChangeNotifierProvider(create: (_) => InvestmentModel()),
        ChangeNotifierProvider.value(value: lock),
      ],
      child: const LuminaFinancesApp(),
    ),
  );
}

class LuminaFinancesApp extends StatelessWidget {
  const LuminaFinancesApp({super.key});

  @override
  Widget build(BuildContext context) {
    final appSettings = Provider.of<AppSettings>(context);

    return MaterialApp(
      navigatorKey: appNavigatorKey,
      scaffoldMessengerKey: appMessengerKey,
      builder: (context, child) => LockGate(
        onSignOut: _signOutFromGate,
        child: child ?? const SizedBox.shrink(),
      ),
      title: 'Lumina Finances',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.light,
        ),
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: Colors.grey[100],
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
        ),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: Brightness.dark,
        ),
        fontFamily: 'Roboto',
        scaffoldBackgroundColor: const Color(0xFF121212),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1F1F1F),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
      ),
      themeMode: appSettings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('pt', 'BR'),
      ],
      home: const WelcomeScreen(),
    );
  }
}

/// "Sair da conta" na tela de consentimento.
Future<void> _signOutFromGate(BuildContext context) async {
  await SessionService.logout(
    transactions: Provider.of<TransactionModel>(context, listen: false),
    goals: Provider.of<FinancialGoalModel>(context, listen: false),
    investments: Provider.of<InvestmentModel>(context, listen: false),
    profile: Provider.of<UserProfile>(context, listen: false),
  );
  appNavigatorKey.currentState?.pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    (route) => false,
  );
}

class _StorageErrorApp extends StatelessWidget {
  const _StorageErrorApp();

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Não foi possível abrir o armazenamento seguro deste aparelho. '
              'Feche e abra o app de novo.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
