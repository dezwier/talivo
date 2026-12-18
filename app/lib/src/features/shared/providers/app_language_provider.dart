import 'package:flutter/foundation.dart';
import 'package:lfd_settings/lfd_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

/// The app's UI language follows the user's languages; there is no choice of
/// its own. Signed in, it is the native language when the app is translated
/// into it, else English; or the learning language when the user switched the
/// app to it ([useLearningLanguage]) and the app is translated into that.
/// Signed out, it stays as it was (the device's, until a user signed in).
class AppLanguageProvider extends ChangeNotifier {
  AppLanguageProvider._(this._auth, this._settings, this._prefs, this._useLearning) {
    _auth.addListener(_apply);
    _apply();
  }

  /// Kept on the device, as the app language itself (lfd_settings SPEC).
  static const useLearningKey = 'app_language_is_learning';

  static Future<AppLanguageProvider> load(AuthProvider auth, AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    return AppLanguageProvider._(auth, settings, prefs, prefs.getBool(useLearningKey) ?? false);
  }

  final AuthProvider _auth;
  final AppSettings _settings;
  final SharedPreferences _prefs;
  bool _useLearning;

  /// The UI language of a Talivo language code (`us` is `en_US`, `br` is
  /// `pt`); null when the app is not translated into it.
  static String? uiLanguageOf(String? code, List<String> uiLanguages) {
    if (code == null || code.isEmpty) return null;
    final ui = _uiOfLanguage[code] ?? code;
    return uiLanguages.contains(ui) ? ui : null;
  }

  /// The UI language for these user languages.
  static String pick({
    required String? native,
    required String? learning,
    required bool useLearning,
    required List<String> uiLanguages,
  }) {
    final learningUi = useLearning ? uiLanguageOf(learning, uiLanguages) : null;
    return learningUi ?? uiLanguageOf(native, uiLanguages) ?? 'en';
  }

  /// Whether the user switched the app to their learning language.
  bool get useLearningLanguage => _useLearning;

  /// Whether the app is translated into [learningCode], so it can switch to it.
  bool canUseLearningLanguage(String? learningCode) =>
      uiLanguageOf(learningCode, _settings.languages) != null;

  Future<void> setUseLearningLanguage(bool value) async {
    if (_useLearning == value) return;
    _useLearning = value;
    notifyListeners();
    _apply();
    await _prefs.setBool(useLearningKey, value);
  }

  void _apply() {
    final user = _auth.currentUser;
    if (user == null || _settings.languages.isEmpty) return;
    _settings.setLanguage(pick(
      native: user.langNative,
      learning: user.langLearning,
      useLearning: _useLearning,
      uiLanguages: _settings.languages,
    ));
  }

  @override
  void dispose() {
    _auth.removeListener(_apply);
    super.dispose();
  }
}

/// Talivo language codes whose UI language has another code: a regional
/// variant (American English, Netherlands Dutch, European Portuguese), or one
/// without a translation of its own (Latin American Spanish).
const _uiOfLanguage = {'us': 'en_US', 'nd': 'nl_NL', 'br': 'pt', 'pt': 'pt_PT', 'xl': 'es'};
