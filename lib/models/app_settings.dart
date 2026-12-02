import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferências de aparência. O tema tem 3 opções (Sistema/Claro/Escuro),
/// persistidas como string ('system'/'light'/'dark').
class AppSettings extends ChangeNotifier {
  static const String themeModeKey = 'themeMode';

  /// Chave antiga (bool). Migrada em [load].
  static const String legacyDarkModeKey = 'isDarkMode';

  ThemeMode _themeMode;

  AppSettings({ThemeMode themeMode = ThemeMode.system})
      : _themeMode = themeMode;

  /// Lê o tema salvo. Se só existir o bool antigo, converte (true → escuro,
  /// false → claro), grava no formato novo e remove a chave antiga.
  static Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    var mode = _decode(prefs.getString(themeModeKey));

    if (!prefs.containsKey(themeModeKey)) {
      final legacy = prefs.getBool(legacyDarkModeKey);
      if (legacy != null) {
        mode = legacy ? ThemeMode.dark : ThemeMode.light;
        await prefs.setString(themeModeKey, _encode(mode));
        await prefs.remove(legacyDarkModeKey);
      }
    }
    return AppSettings(themeMode: mode);
  }

  ThemeMode get themeMode => _themeMode;

  /// Só para compilar telas que ainda leem o valor antigo. Não reflete o modo
  /// efetivo quando o tema é "Sistema": use Theme.of(context).brightness.
  bool get isDarkMode => _themeMode == ThemeMode.dark;

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(themeModeKey, _encode(mode));
  }

  static ThemeMode _decode(String? value) => switch (value) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  static String _encode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
}
