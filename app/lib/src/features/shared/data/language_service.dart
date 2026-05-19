import 'package:flutter/foundation.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

class LanguageService {
  static Future<List<Language>> getLanguages() async {
    try {
      // Languages endpoint doesn't require authentication
      final data = await ApiClient().get('/languages', skipAuth: true) as Map<String, dynamic>;
      final languagesList = data['languages'] as List<dynamic>;
      return languagesList
          .map((lang) => Language.fromJson(lang as Map<String, dynamic>))
          .toList();
    } on ApiException catch (e) {
      // Log error for debugging
      debugPrint('Error fetching languages: ${e.message}');
      return [];
    } catch (e) {
      // Log unexpected errors
      debugPrint('Unexpected error fetching languages: $e');
      return [];
    }
  }
}

