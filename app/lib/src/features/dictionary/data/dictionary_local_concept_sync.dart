import 'package:archipelago/src/core/images/concept_image_cache.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/providers/card_processing_store.dart';

/// Keeps dictionary list pin state, disk cache, and image bytes aligned after
/// a concept is deleted or refreshed from the API.
class DictionaryLocalConceptSync {
  DictionaryLocalConceptSync._();

  static Future<void> onConceptDeleted({
    required int conceptId,
    required int? userId,
    CardProcessingStore? processingStore,
  }) async {
    processingStore?.forgetConcept(conceptId);
    await ApiResponseCache.instance.removeConceptFromDictionary(
      userId,
      conceptId,
    );
    await ConceptImageCache.evictConcept(conceptId);
  }

  static Future<void> onConceptUpdatedFromApi({
    required int? userId,
    required Map<String, dynamic> itemJson,
  }) async {
    await ApiResponseCache.instance.upsertDictionaryConcept(userId, itemJson);
  }
}
