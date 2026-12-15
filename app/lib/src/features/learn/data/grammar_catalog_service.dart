import 'package:flutter/foundation.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';

class GrammarCatalogService {
  static final Map<String, Future<GrammarCatalogList>> _catalogInFlight = {};

  /// Bumped after the user's course moved to another model, so open screens
  /// (the Course tab) reload their catalog.
  static final ValueNotifier<int> courseModelChanged = ValueNotifier<int>(0);

  static String _featuresKey(String learning, String native) =>
      '${learning.trim().toLowerCase()}|${native.trim().toLowerCase()}';

  /// Fetch language-features catalog features for the user's learning language.
  ///
  /// Returns features sorted by `step` (YAML order). Concurrent callers for the
  /// same language pair share one in-flight request.
  static Future<List<GrammarCatalogFeature>> getFeatures({
    required String learningLanguageCode,
    required String nativeLanguageCode,
  }) async {
    final catalog = await getCatalog(
      learningLanguageCode: learningLanguageCode,
      nativeLanguageCode: nativeLanguageCode,
    );
    return catalog.features;
  }

  /// Fetch the catalog list plus generation metadata (`update_available`).
  static Future<GrammarCatalogList> getCatalog({
    required String learningLanguageCode,
    required String nativeLanguageCode,
  }) {
    final key = _featuresKey(learningLanguageCode, nativeLanguageCode);
    final existing = _catalogInFlight[key];
    if (existing != null) return existing;
    final task = () async {
      try {
        final data = await ApiClient().get(
          '/grammar-catalog',
          queryParameters: {
            'learning_language_code': learningLanguageCode.trim().toLowerCase(),
            'native_language_code': nativeLanguageCode.trim().toLowerCase(),
          },
        ) as Map<String, dynamic>;
        return GrammarCatalogList.fromJson(data);
      } on ApiException {
        rethrow;
      } catch (e) {
        throw ApiException(
          'Failed to load language features catalog: ${e.toString()}',
        );
      } finally {
        _catalogInFlight.remove(key);
      }
    }();
    _catalogInFlight[key] = task;
    return task;
  }

  /// Pin the current user to a catalog generation for their pair.
  /// Omitting [model] selects the latest generation.
  static Future<void> onboardCatalog({String? model}) async {
    try {
      await ApiClient().post(
        '/grammar-catalog/onboard',
        body: {
          if (model != null && model.trim().isNotEmpty) 'model': model.trim(),
        },
      );
      courseModelChanged.value++;
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        'Failed to update grammar catalog: ${e.toString()}',
      );
    }
  }

  /// Fetch the localized grammar article for one catalog feature.
  static Future<GrammarArticle> getArticle({
    required int grammarCatalogId,
    required String nativeLanguageCode,
  }) async {
    try {
      final data = await ApiClient().get(
        '/grammar-catalog/$grammarCatalogId/article',
        queryParameters: {
          'language_code': nativeLanguageCode.trim().toLowerCase(),
        },
      ) as Map<String, dynamic>;

      return GrammarArticle.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Failed to load grammar article: ${e.toString()}');
    }
  }

  static Future<GrammarTaggedLemmasResponse> getTaggedLemmas({
    required int grammarCatalogId,
  }) async {
    try {
      final data = await ApiClient().get(
        '/grammar-catalog/$grammarCatalogId/tagged-lemmas',
      ) as Map<String, dynamic>;

      return GrammarTaggedLemmasResponse.fromJson(data);
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        'Failed to load tagged lemmas: ${e.toString()}',
      );
    }
  }

  /// Set favorite on a grammar article (authenticated users only; no-op on failure).
  static Future<void> setArticleFavorite({
    required int grammarArticleId,
    required bool isFavorite,
  }) async {
    if (grammarArticleId <= 0) return;
    try {
      await ApiClient().patch(
        '/grammar-catalog/articles/$grammarArticleId/favorite',
        body: {'is_favorite': isFavorite},
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// Begin a foreground reading or quiz session (authenticated; no-op on failure).
  static Future<void> startArticleReading({
    required int grammarArticleId,
    bool creditReadSeconds = true,
  }) async {
    if (grammarArticleId <= 0) return;
    try {
      await ApiClient().post(
        '/grammar-catalog/articles/$grammarArticleId/reading/start',
        body: {'credit_read_seconds': creditReadSeconds},
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// End the current foreground reading or quiz session (authenticated; no-op on failure).
  static Future<void> stopArticleReading({
    required int grammarArticleId,
    bool creditReadSeconds = true,
  }) async {
    if (grammarArticleId <= 0) return;
    try {
      await ApiClient().post(
        '/grammar-catalog/articles/$grammarArticleId/reading/stop',
        body: {'credit_read_seconds': creditReadSeconds},
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// Mark grammar article read or unread (authenticated users only; no-op on failure).
  static Future<void> setArticleRead({
    required int grammarArticleId,
    required bool isRead,
  }) async {
    if (grammarArticleId <= 0) return;
    try {
      await ApiClient().patch(
        '/grammar-catalog/articles/$grammarArticleId/read',
        body: {'is_read': isRead},
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// Record one quiz attempt (authenticated users only; no-op on failure).
  static Future<void> recordQuestionAnswer({
    required int grammarQuestionId,
    required bool succeeded,
  }) async {
    if (grammarQuestionId <= 0) return;
    try {
      await ApiClient().post(
        '/grammar-catalog/questions/$grammarQuestionId/answers',
        body: {'succeeded': succeeded},
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// Persist thumbs-up / thumbs-down on a grammar question (no-op on failure).
  static Future<void> setQuestionFeedback({
    required int grammarQuestionId,
    required bool liked,
    required bool disliked,
  }) async {
    if (grammarQuestionId <= 0) return;
    try {
      await ApiClient().patch(
        '/grammar-catalog/questions/$grammarQuestionId/feedback',
        body: {'liked': liked, 'disliked': disliked},
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// Sample unused-today practice questions from every read course article.
  static Future<GrammarPracticeSession> startCoursePracticeSession({
    List<int>? grammarCatalogIds,
  }) async {
    try {
      final ids = [
        for (final id in grammarCatalogIds ?? const <int>[])
          if (id > 0) id,
      ];
      final data = await ApiClient().post(
        '/grammar-catalog/course-practice-session',
        body: <String, dynamic>{
          if (ids.isNotEmpty) 'grammar_catalog_ids': ids,
        },
      );
      if (data is! Map) {
        throw ApiException('Failed to start grammar practice');
      }
      return GrammarPracticeSession.fromJson(
        Map<String, dynamic>.from(data),
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        'Failed to start grammar practice: ${e.toString()}',
      );
    }
  }

  /// Sample unused-today practice questions, or ask the server to generate more.
  ///
  /// Positional [grammarCatalogId] so this can be used as a
  /// `Future<GrammarPracticeSession> Function(int)` tear-off.
  static Future<GrammarPracticeSession> startPracticeSession(
    int grammarCatalogId,
  ) async {
    try {
      final data = await ApiClient().post(
        '/grammar-catalog/$grammarCatalogId/practice-session',
        body: const <String, dynamic>{},
      );
      if (data is! Map) {
        throw ApiException('Failed to start grammar practice');
      }
      return GrammarPracticeSession.fromJson(
        Map<String, dynamic>.from(data),
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        'Failed to start grammar practice: ${e.toString()}',
      );
    }
  }

  /// Admin: rewrite the article body without replacing the quiz bank.
  static Future<GrammarArticle> regenerateArticle(int grammarCatalogId) async {
    try {
      final data = await ApiClient().post(
        '/grammar-catalog/$grammarCatalogId/regenerate-article',
        body: const <String, dynamic>{},
        timeout: ApiClient.longTimeout,
      );
      if (data is! Map) {
        throw ApiException('Failed to regenerate grammar article');
      }
      return GrammarArticle.fromJson(Map<String, dynamic>.from(data));
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        'Failed to regenerate grammar article: ${e.toString()}',
      );
    }
  }

  /// Admin: enqueue the same practice-only question top-up as Practice.
  static Future<GrammarPracticeSession> generatePracticeQuestions(
    int grammarCatalogId,
  ) async {
    try {
      final data = await ApiClient().post(
        '/grammar-catalog/$grammarCatalogId/generate-practice-questions',
        body: const <String, dynamic>{},
      );
      if (data is! Map) {
        throw ApiException('Failed to generate practice questions');
      }
      return GrammarPracticeSession.fromJson(
        Map<String, dynamic>.from(data),
      );
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException(
        'Failed to generate practice questions: ${e.toString()}',
      );
    }
  }
}
