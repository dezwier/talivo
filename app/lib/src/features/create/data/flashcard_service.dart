import 'dart:io';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/create/data/lemma_service.dart';
import 'package:archipelago/src/features/create/data/image_service.dart';

/// Facade class that delegates to specialized services.
/// This maintains backward compatibility while the implementation is split across multiple files.
class FlashcardService {
  // Concept operations
  static Future<Map<String, dynamic>> previewConcept({
    required String term,
    int? topicId,
    String? coreMeaningEn,
    required List<String> languages,
    List<String>? excludedSenses,
  }) =>
      ConceptService.previewConcept(
        term: term,
        topicId: topicId,
        coreMeaningEn: coreMeaningEn,
        languages: languages,
        excludedSenses: excludedSenses,
      );

  static Future<Map<String, dynamic>> confirmConcept({
    required String term,
    int? topicId,
    int? userId,
    required Map<String, dynamic> conceptData,
    required List<Map<String, dynamic>> cardsData,
  }) =>
      ConceptService.confirmConcept(
        term: term,
        topicId: topicId,
        userId: userId,
        conceptData: conceptData,
        cardsData: cardsData,
      );

  static Future<Map<String, dynamic>> createConcept({
    required String term,
    int? topicId,
    int? userId,
    String? coreMeaningEn,
    required List<String> languages,
    List<String>? excludedSenses,
  }) =>
      ConceptService.createConcept(
        term: term,
        topicId: topicId,
        userId: userId,
        coreMeaningEn: coreMeaningEn,
        languages: languages,
        excludedSenses: excludedSenses,
      );

  static Future<Map<String, dynamic>> createConceptOnly({
    required String term,
    String? description,
    String? attribution,
    int? topicId,
    List<int>? topicIds,
    int? userId,
    DateTime? photoCreatedAt,
  }) =>
      ConceptService.createConceptOnly(
        term: term,
        description: description,
        attribution: attribution,
        topicId: topicId,
        topicIds: topicIds,
        userId: userId,
        photoCreatedAt: photoCreatedAt,
      );

  static Future<Map<String, dynamic>> getConceptsWithMissingLanguages({
    required List<String> languages,
    List<int>? topicIds,
    bool includeWithoutTopic = false,
    String? search,
  }) =>
      ConceptService.getConceptsWithMissingLanguages(
        languages: languages,
        topicIds: topicIds,
        includeWithoutTopic: includeWithoutTopic,
        search: search,
      );

  // Lemma operations
  static Future<Map<String, dynamic>> generateLemma({
    required String term,
    required String targetLanguage,
    String? description,
    String? attribution,
    int? conceptId,
  }) =>
      LemmaService.generateLemma(
        term: term,
        targetLanguage: targetLanguage,
        description: description,
        attribution: attribution,
        conceptId: conceptId,
      );

  static Future<Map<String, dynamic>> generateLemmasBatch({
    required String term,
    required List<String> targetLanguages,
    String? description,
    String? attribution,
    int? conceptId,
    bool notifyCardReady = true,
  }) =>
      LemmaService.generateLemmasBatch(
        term: term,
        targetLanguages: targetLanguages,
        description: description,
        attribution: attribution,
        conceptId: conceptId,
        notifyCardReady: notifyCardReady,
      );

  static Future<Map<String, dynamic>> generateCardsForConcept({
    required int conceptId,
    required List<String> languages,
    String? authToken,
    bool notifyCardReady = true,
  }) =>
      LemmaService.generateCardsForConcept(
        conceptId: conceptId,
        languages: languages,
        authToken: authToken,
        notifyCardReady: notifyCardReady,
      );

  static Future<Map<String, dynamic>> generateCardsForConcepts({
    required List<int> conceptIds,
    required List<String> languages,
  }) =>
      LemmaService.generateCardsForConcepts(
        conceptIds: conceptIds,
        languages: languages,
      );

  // Image operations
  static Future<Map<String, dynamic>> uploadConceptImage({
    required int conceptId,
    File? imageFile,
    List<int>? bytes,
    String? filename,
  }) =>
      ImageService.uploadConceptImage(
        conceptId: conceptId,
        imageFile: imageFile,
        bytes: bytes,
        filename: filename,
      );

  static Future<Map<String, dynamic>> generateImagePreview({
    required String term,
    String? description,
    String? topicDescription,
  }) =>
      ImageService.generateImagePreview(
        term: term,
        description: description,
        topicDescription: topicDescription,
      );
}
