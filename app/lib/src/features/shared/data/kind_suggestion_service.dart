import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/domain/kind_suggestion.dart';

/// The cards the AI would move to the other subject, and the user's answer. Errors are thrown.
class KindSuggestionService {
  const KindSuggestionService();

  Future<List<KindSuggestion>> list() async {
    final data = await ApiClient().get('/concepts/kind-suggestions') as List<dynamic>;
    return [for (final item in data) KindSuggestion.fromJson(item as Map<String, dynamic>)];
  }

  /// Moves the cards as suggested, or keeps them ([accept]); either way they are not asked again.
  Future<void> answer(List<int> conceptIds, {required bool accept}) async {
    await ApiClient().post(
      '/concepts/kind-suggestions/answer',
      body: {'concept_ids': conceptIds, 'accept': accept},
    );
  }
}
