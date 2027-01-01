import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

/// Keeps the dictionary disk cache and image bytes aligned after a concept is
/// deleted or refreshed from the API. Callers forget the concept in
/// `CardProcessingStore` themselves.
class DictionaryLocalConceptSync {
  DictionaryLocalConceptSync._();

  static Future<void> onConceptDeleted({
    required int conceptId,
    required int? userId,
  }) async {
    await ApiResponseCache.instance.removeConceptFromDictionary(
      userId,
      conceptId,
    );
    await ConceptImageCache.evictConcept(conceptId);
  }

  /// [pair]: the languages [itemJson] was asked for.
  static Future<void> onConceptUpdatedFromApi({
    required int? userId,
    required Map<String, dynamic> itemJson,
    required ({String native, String learning}) pair,
  }) async {
    await ApiResponseCache.instance.upsertDictionaryConcept(userId, itemJson, pair: pair);
  }
}
