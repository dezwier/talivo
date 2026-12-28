import 'dart:io';
import 'package:archipelago/src/features/create/data/concept_service.dart';
import 'package:archipelago/src/features/create/data/lemma_service.dart';
import 'package:archipelago/src/features/create/data/image_service.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

/// Facade class that delegates to specialized services.
/// This maintains backward compatibility while the implementation is split across multiple files.
class FlashcardService {
  // Concept operations
  static Future<Map<String, dynamic>> createConceptOnly({
    required String term,
    required CardKind kind,
    String? description,
    String? attribution,
    int? topicId,
    List<int>? topicIds,
    int? userId,
    DateTime? photoCreatedAt,
  }) =>
      ConceptService.createConceptOnly(
        term: term,
        kind: kind,
        description: description,
        attribution: attribution,
        topicId: topicId,
        topicIds: topicIds,
        userId: userId,
        photoCreatedAt: photoCreatedAt,
      );

  // Lemma operations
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
    String? previousImageUrl,
  }) =>
      ImageService.uploadConceptImage(
        conceptId: conceptId,
        imageFile: imageFile,
        bytes: bytes,
        filename: filename,
        previousImageUrl: previousImageUrl,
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
