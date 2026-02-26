import 'package:flutter/material.dart';

/// Provides app theme mode (light/dark/system) for use by the root [MaterialApp].
/// Updated when the user changes appearance in profile settings.
class ThemeModeProvider extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.system;

  ThemeMode get themeMode => _themeMode;

  void setThemeMode(ThemeMode value) {
    if (_themeMode == value) return;
    _themeMode = value;
    notifyListeners();
  }
}
