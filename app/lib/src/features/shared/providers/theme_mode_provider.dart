import 'package:flutter/material.dart';

/// Provides app theme mode (light/dark) for use by the root [MaterialApp].
/// Updated when the user toggles dark mode in profile settings.
class ThemeModeProvider extends ChangeNotifier {
  bool _isDarkMode = false;

  bool get isDarkMode => _isDarkMode;

  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;

  void setDarkMode(bool value) {
    if (_isDarkMode == value) return;
    _isDarkMode = value;
    notifyListeners();
  }
}
