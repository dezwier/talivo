import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// One bullet: word group (in lemma language) + one-sentence explanation (in user language).
class GrammarBreakdownItem {
  const GrammarBreakdownItem({
    required this.wordGroup,
    required this.explanation,
  });

  final String wordGroup;
  final String explanation;

  factory GrammarBreakdownItem.fromJson(Map<String, dynamic> json) {
    return GrammarBreakdownItem(
      wordGroup: (json['word_group'] as String? ?? '').trim(),
      explanation: (json['explanation'] as String? ?? '').trim(),
    );
  }
}

/// Service for fetching grammatical breakdown of lemmas (word groups + explanations).
class GrammarBreakdownService {
  /// Fetches grammatical breakdown for [lemmaId].
  /// Uses [explanationLanguageCode] (e.g. user's native); if null, backend uses user's profile language.
  ///
  /// Returns list of [GrammarBreakdownItem] or throws [ApiException].
  static Future<List<GrammarBreakdownItem>> getBreakdown({
    required int lemmaId,
    String? explanationLanguageCode,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (explanationLanguageCode != null &&
          explanationLanguageCode.trim().isNotEmpty) {
        queryParams['explanation_language'] =
            explanationLanguageCode.trim().toLowerCase();
      }
      final path = '/grammar-breakdown/$lemmaId';
      final data = await ApiClient().get(
        path,
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      ) as Map<String, dynamic>?;
      if (data == null) {
        return [];
      }
      final breakdown = data['breakdown'] as List<dynamic>?;
      if (breakdown == null) {
        return [];
      }
      return breakdown
          .map((e) => GrammarBreakdownItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Failed to load grammatical breakdown: $e');
    }
  }
}
