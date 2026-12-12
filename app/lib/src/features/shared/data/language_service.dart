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
      debugPrint('Error fetching languages: ${e.message}');
      // LanguagesProvider keeps the list it has; an empty list would hide every language.
      rethrow;
    } catch (e) {
      debugPrint('Unexpected error fetching languages: $e');
      rethrow;
    }
  }
}

