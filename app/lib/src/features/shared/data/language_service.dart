import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

class LanguageService {
  static Future<List<Language>> getLanguages() async {
    try {
      final data = await ApiClient().get('/languages') as Map<String, dynamic>;
      final languagesList = data['languages'] as List<dynamic>;
      return languagesList
          .map((lang) => Language.fromJson(lang as Map<String, dynamic>))
          .toList();
    } on ApiException {
      return [];
    } catch (e) {
      return [];
    }
  }
}

