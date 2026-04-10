import 'package:archipelago/src/features/shared/domain/language.dart';

class LanguageVisibilityManager {
  /// Upper bound on how many languages may be visible at once (dictionary / filter UI).
  static const int maxVisibleLanguages = 2;

  Map<String, bool> _languageVisibility = {};
  List<String> _languagesToShow = [];
  bool _hasInitializedOnStartup = false;
  bool _initializedForLoggedOutUser = false;

  Map<String, bool> get languageVisibility => _languageVisibility;
  List<String> get languagesToShow => _languagesToShow;

  void initializeForLoggedOutUser(List<Language> allLanguages) {
    _languageVisibility = {
      for (var lang in allLanguages) 
        lang.code: lang.code.toLowerCase() == 'en'
    };
    _languagesToShow = ['en'];
    
    // Mark as initialized for logged out user (can be overridden if user data loads)
    _hasInitializedOnStartup = true;
    _initializedForLoggedOutUser = true;
  }

  void initializeForLoggedInUser(
    List<Language> allLanguages,
    String? sourceCode,
    String? targetCode, {
    bool forceReset = false,
  }) {
    // Initialize all languages to false, then enable native and learning languages
    _languageVisibility = {
      for (var lang in allLanguages) 
        lang.code: false
    };
    
    // Enable native and learning languages (check for null and empty strings)
    final validSourceCode = sourceCode != null && sourceCode.isNotEmpty ? sourceCode : null;
    final validTargetCode = targetCode != null && targetCode.isNotEmpty ? targetCode : null;
    
    if (validSourceCode != null) {
      _languageVisibility[validSourceCode] = true;
    }
    if (validTargetCode != null) {
      _languageVisibility[validTargetCode] = true;
    }
    
    _languagesToShow = [];
    if (validSourceCode != null) {
      _languagesToShow.add(validSourceCode);
    }
    if (validTargetCode != null && validTargetCode != validSourceCode) {
      _languagesToShow.add(validTargetCode);
    }
    
    // Mark as initialized on startup (for logged in user)
    // If forceReset is true, allow resetting even if already initialized (for login scenarios)
    if (forceReset || !_hasInitializedOnStartup) {
      _hasInitializedOnStartup = true;
    }
    _initializedForLoggedOutUser = false; // Clear logged out flag
  }

  void toggleLanguageVisibility(String languageCode) {
    // Mark that user has made manual changes (no longer on startup initialization)
    _hasInitializedOnStartup = true;
    
    // Get current state - default to false if not in map
    final wasVisible = _languageVisibility[languageCode] ?? false;
    final willBeVisible = !wasVisible;
    
    // Prevent disabling if this is the last visible language
    if (wasVisible && !willBeVisible) {
      final visibleCount = _languageVisibility.values.where((v) => v == true).length;
      if (visibleCount <= 1) {
        return; // Don't proceed with the change
      }
    }

    // At most [maxVisibleLanguages] may be on at once
    if (!wasVisible && willBeVisible) {
      final visibleCount =
          _languageVisibility.values.where((v) => v == true).length;
      if (visibleCount >= maxVisibleLanguages) {
        return;
      }
    }

    // Ensure the language is in the map
    if (!_languageVisibility.containsKey(languageCode)) {
      _languageVisibility[languageCode] = false;
    }
    
    _languageVisibility[languageCode] = willBeVisible;
    
    if (!wasVisible && willBeVisible) {
      // Language was just enabled - append to the end of the list
      if (!_languagesToShow.contains(languageCode)) {
        _languagesToShow.add(languageCode);
      }
    } else if (wasVisible && !willBeVisible) {
      // Language was just disabled - remove from the list
      _languagesToShow.remove(languageCode);
    }
  }
  
  /// Check if we should initialize on startup (only if not already initialized)
  /// Also allows re-initialization if we initialized for logged out user but user data is now available
  bool shouldInitializeOnStartup({bool allowReinitForLoggedIn = false}) {
    if (allowReinitForLoggedIn && _initializedForLoggedOutUser) {
      // Allow re-initialization if we previously initialized for logged out user
      return true;
    }
    return !_hasInitializedOnStartup && _languagesToShow.isEmpty;
  }

  List<String> getVisibleLanguageCodes() {
    // Return languages in the order they were added to visibility (languagesToShow)
    // This preserves the order in which languages were enabled, which is important for sorting
    return _languagesToShow
        .where((langCode) => _languageVisibility[langCode] == true)
        .toList();
  }
}

