import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lumina_finances/models/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sem nada salvo o padrão é Sistema', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    expect(s.themeMode, ThemeMode.system);
  });

  test('bool antigo true migra para escuro e grava a string nova', () async {
    SharedPreferences.setMockInitialValues({'isDarkMode': true});
    final s = await AppSettings.load();
    expect(s.themeMode, ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('themeMode'), 'dark');
    expect(prefs.containsKey('isDarkMode'), isFalse);
  });

  test('bool antigo false migra para claro (mantém a escolha)', () async {
    SharedPreferences.setMockInitialValues({'isDarkMode': false});
    final s = await AppSettings.load();
    expect(s.themeMode, ThemeMode.light);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('themeMode'), 'light');
  });

  test('a string nova vence o bool antigo', () async {
    SharedPreferences.setMockInitialValues(
        {'isDarkMode': true, 'themeMode': 'system'});
    final s = await AppSettings.load();
    expect(s.themeMode, ThemeMode.system);
  });

  test('valor desconhecido cai em Sistema', () async {
    SharedPreferences.setMockInitialValues({'themeMode': 'xyz'});
    final s = await AppSettings.load();
    expect(s.themeMode, ThemeMode.system);
  });

  for (final entry in {
    ThemeMode.system: 'system',
    ThemeMode.light: 'light',
    ThemeMode.dark: 'dark',
  }.entries) {
    test('persiste ${entry.value} e recarrega', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await AppSettings.load();
      var notified = 0;
      s.addListener(() => notified++);
      await s.setThemeMode(entry.key);
      expect(s.themeMode, entry.key);
      expect(notified, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('themeMode'), entry.value);
      final again = await AppSettings.load();
      expect(again.themeMode, entry.key);
    });
  }

  test('isDarkMode (compatibilidade) só é true em Escuro', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await AppSettings.load();
    expect(s.isDarkMode, isFalse);
    await s.setThemeMode(ThemeMode.dark);
    expect(s.isDarkMode, isTrue);
  });
}
