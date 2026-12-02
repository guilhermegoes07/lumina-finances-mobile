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
import 'package:cryptography_flutter/cryptography_flutter.dart';
import 'security/security_bootstrap.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // AES-GCM nativo (Keystore/CryptoKit) quando disponível.
  FlutterCryptography.enable();

  // DEK + migração dos dados em claro para o armazenamento cifrado.
  await SecurityBootstrap.run();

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
