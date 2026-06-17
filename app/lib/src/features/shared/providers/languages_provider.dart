import 'dart:async';

import 'package:flutter/material.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';
import 'package:archipelago/src/features/shared/data/language_service.dart';

/// Provider that manages the enabled teaching languages list from GET /languages.
class LanguagesProvider extends ChangeNotifier {
  List<Language> _languages = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _isInitialized = false;
  DateTime? _cachedAt;
  Timer? _foregroundPollTimer;
  bool _loadInFlight = false;

  static const Duration cacheTtl = Duration(minutes: 60);

  LanguagesProvider() {
    unawaited(refresh());
  }

  List<Language> get languages => _languages;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isInitialized => _isInitialized;

  /// Whether Google Cloud TTS is configured for [languageCode] (from API `has_tts`).
  bool hasTts(String languageCode) {
    final code = languageCode.trim().toLowerCase();
    for (final language in _languages) {
      if (language.code == code) return language.hasTts;
    }
    return false;
  }

  /// Fetch enabled languages; respects [cacheTtl] unless [force] is true.
  Future<void> refresh({bool force = false}) async {
    if (_loadInFlight) return;
    if (!force &&
        _isInitialized &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < cacheTtl) {
      return;
    }

    _loadInFlight = true;
    final showLoading = _languages.isEmpty;
    if (showLoading) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final languages = await LanguageService.getLanguages();
      if (languages.isEmpty) {
        _errorMessage = 'Could not load languages. Please try again.';
        if (_languages.isEmpty) {
          _isInitialized = false;
          _cachedAt = null;
        }
      } else {
        _languages = languages;
        _errorMessage = null;
        _isInitialized = true;
        _cachedAt = DateTime.now();
      }
    } catch (e) {
      _errorMessage = 'Failed to load languages: ${e.toString()}';
      if (_languages.isEmpty) {
        _isInitialized = false;
        _cachedAt = null;
      }
    } finally {
      _loadInFlight = false;
      _isLoading = false;
      notifyListeners();
    }
  }

  void startForegroundPolling() {
    _foregroundPollTimer ??= Timer.periodic(cacheTtl, (_) {
      unawaited(refresh());
    });
  }

  void stopForegroundPolling() {
    _foregroundPollTimer?.cancel();
    _foregroundPollTimer = null;
  }

  @override
  void dispose() {
    stopForegroundPolling();
    super.dispose();
  }

  static void clearCacheForTests() {
    // No static cache; kept for test symmetry with other services.
  }
}
