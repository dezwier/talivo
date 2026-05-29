import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _appLanguageKey = 'app_language';

/// Supported app UI locale codes.
const List<String> supportedAppLanguageCodes = [
  'en',
  'nl',
  'lt',
  'de',
  'es',
  'it',
  'pt',
];

/// Fallback locale when device locale is not supported or stored value is invalid.
Locale get defaultAppLocale => const Locale('en');

/// Returns the device locale if it is supported by the app; otherwise [defaultAppLocale].
Locale get deviceLocaleIfSupported {
  final deviceCode = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  return supportedAppLanguageCodes.contains(deviceCode)
      ? Locale(deviceCode)
      : defaultAppLocale;
}

/// Provider for the app UI language (stored locally, independent of native/learning language).
class AppLocaleProvider extends ChangeNotifier {
  Locale? _locale;
  bool _isLoaded = false;

  AppLocaleProvider() {
    unawaited(_loadFromPrefs());
  }

  /// Current locale. Null until loaded from preferences; then never null (falls back to [defaultAppLocale]).
  Locale? get locale => _locale;

  /// True after initial load from SharedPreferences has completed.
  bool get isLoaded => _isLoaded;

  /// Supported locales for the app UI.
  static List<Locale> get supportedLocales =>
      supportedAppLanguageCodes.map((code) => Locale(code)).toList();

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_appLanguageKey);
    if (code != null && supportedAppLanguageCodes.contains(code)) {
      _locale = Locale(code);
    } else {
      if (code == null) {
        // First open: use device language if supported
        _locale = deviceLocaleIfSupported;
      } else {
        // Stored value was invalid; fix to fallback
        _locale = defaultAppLocale;
        await prefs.setString(_appLanguageKey, 'en');
      }
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// Sets the app language and persists it. The app will rebuild with the new locale.
  Future<void> setLocale(Locale locale) async {
    final code = locale.languageCode;
    if (!supportedAppLanguageCodes.contains(code)) return;
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_appLanguageKey, code);
    notifyListeners();
  }
}
