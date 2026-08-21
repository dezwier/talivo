import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_request_scope.dart';

/// Title-case the last dotted YAML name segment when no LLM title exists.
String grammarCatalogFallbackTitle(String featureName) {
  final parts = [
    for (final part in featureName.split('.'))
      if (part.trim().isNotEmpty)
        part.trim().replaceAll(RegExp(r'[_-]+'), ' ').trim(),
  ].where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  return parts.last
      .split(RegExp(r'\s+'))
      .map((word) {
        if (word.isEmpty) return word;
        final lower = word.toLowerCase();
        return '${lower[0].toUpperCase()}${lower.substring(1)}';
      })
      .join(' ');
}

/// One language-features catalog feature (e.g. YAML entry), returned from `/grammar-catalog`.
class GrammarCatalogFeature {
  GrammarCatalogFeature({
    required this.id,
    required this.name,
    required this.articleTitle,
    required this.articleDescription,
    required this.cefr,
    required this.lemmaCount,
    this.step,
    this.articleRead = false,
    this.articleFavorite = false,
  });

  final int id;
  final String name;
  final String articleTitle;
  final String articleDescription;
  final String cefr;
  final int lemmaCount;
  final int? step;
  final bool articleRead;
  final bool articleFavorite;

  /// LLM article title when present; otherwise a readable YAML name.
  String get displayTitle {
    final titled = articleTitle.trim();
    if (titled.isNotEmpty) return titled;
    return grammarCatalogFallbackTitle(name);
  }

  factory GrammarCatalogFeature.fromJson(Map<String, dynamic> json) {
    return GrammarCatalogFeature(
      id: json['id'] as int,
      name: (json['name'] as String? ?? '').trim(),
      articleTitle: (json['article_title'] as String? ?? '').trim(),
      articleDescription: (json['article_description'] as String? ?? '').trim(),
      cefr: (json['cefr'] as String? ?? '').trim(),
      lemmaCount: (json['lemma_count'] as int?) ?? 0,
      step: json['step'] as int?,
      articleRead: json['article_read'] as bool? ?? false,
      articleFavorite: json['article_favorite'] as bool? ?? false,
    );
  }

  GrammarCatalogFeature copyWith({
    bool? articleRead,
    bool? articleFavorite,
  }) {
    return GrammarCatalogFeature(
      id: id,
      name: name,
      articleTitle: articleTitle,
      articleDescription: articleDescription,
      cefr: cefr,
      lemmaCount: lemmaCount,
      step: step,
      articleRead: articleRead ?? this.articleRead,
      articleFavorite: articleFavorite ?? this.articleFavorite,
    );
  }
}

class GrammarTaggedLemma {
  GrammarTaggedLemma({
    required this.lemmaId,
    required this.conceptId,
    required this.term,
    required this.languageCode,
    this.imageUrl,
  });

  final int lemmaId;
  final int conceptId;
  final String term;
  final String languageCode;
  final String? imageUrl;
  String get translation => term;

  factory GrammarTaggedLemma.fromJson(Map<String, dynamic> json) {
    return GrammarTaggedLemma(
      lemmaId: json['lemma_id'] as int,
      conceptId: json['concept_id'] as int,
      term: (json['term'] as String? ?? '').trim(),
      languageCode: (json['language_code'] as String? ?? '').trim(),
      imageUrl: (json['image_url'] as String?)?.trim(),
    );
  }
}

class GrammarTaggedLemmasResponse {
  GrammarTaggedLemmasResponse({
    required this.count,
    required this.lemmas,
  });

  final int count;
  final List<GrammarTaggedLemma> lemmas;

  factory GrammarTaggedLemmasResponse.fromJson(Map<String, dynamic> json) {
    final lemmasJson = json['lemmas'] as List<dynamic>? ?? const [];
    return GrammarTaggedLemmasResponse(
      count: (json['count'] as int?) ?? lemmasJson.length,
      lemmas: lemmasJson
          .map((e) => GrammarTaggedLemma.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// Localized grammar article content, returned from `/grammar-catalog/{id}/article`.
class GrammarArticle {
  GrammarArticle({
    required this.id,
    required this.title,
    required this.description,
    required this.text,
    this.totalReadSeconds = 0,
    this.articleRead = false,
  });

  final int id;
  final String title;
  final String description;
  final String text;
  final int totalReadSeconds;
  final bool articleRead;

  factory GrammarArticle.fromJson(Map<String, dynamic> json) {
    return GrammarArticle(
      id: (json['id'] as int?) ?? 0,
      title: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      text: (json['text'] as String? ?? '').trim(),
      totalReadSeconds: (json['total_read_seconds'] as int?) ?? 0,
      articleRead: json['article_read'] as bool? ?? false,
    );
  }

  /// Catalog metadata when the LLM article body has not been written yet.
  factory GrammarArticle.fromFeature(GrammarCatalogFeature feature) {
    return GrammarArticle(
      id: feature.id,
      title: feature.displayTitle,
      description: feature.articleDescription,
      text: '',
    );
  }

  bool get hasBody => text.trim().isNotEmpty;

  GrammarArticle withFeatureFallback(GrammarCatalogFeature? feature) {
    if (feature == null) return this;
    final nextTitle = title.isNotEmpty ? title : feature.displayTitle;
    final nextDescription =
        description.isNotEmpty ? description : feature.articleDescription;
    final nextId = id > 0 ? id : feature.id;
    if (nextTitle == title && nextDescription == description && nextId == id) {
      return this;
    }
    return GrammarArticle(
      id: nextId,
      title: nextTitle,
      description: nextDescription,
      text: text,
      totalReadSeconds: totalReadSeconds,
      articleRead: articleRead,
    );
  }

  String headingTitle(GrammarCatalogFeature? feature) {
    if (title.trim().isNotEmpty) return title.trim();
    return feature?.displayTitle ?? '';
  }
}

class GrammarCatalogService {
  static final Map<String, Future<List<GrammarCatalogFeature>>>
      _featuresInFlight = {};

  /// Fetch language-features catalog features for the user's learning language.
  ///
  /// Returns features sorted by `step` (YAML order). Concurrent callers for the
  /// same user and language pair share one in-flight request.
  static Future<List<GrammarCatalogFeature>> getFeatures({
    required String learningLanguageCode,
    required String nativeLanguageCode,
    int? userId,
  }) {
    final key = GrammarCatalogRequestScope(
      userId: userId,
      learningLanguageCode: learningLanguageCode.trim().toLowerCase(),
      nativeLanguageCode: nativeLanguageCode.trim().toLowerCase(),
    ).cacheKey;
    final existing = _featuresInFlight[key];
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

        final featuresJson = data['features'] as List<dynamic>? ?? const [];
        return featuresJson
            .map((e) =>
                GrammarCatalogFeature.fromJson(e as Map<String, dynamic>))
            .toList();
      } on ApiException {
        rethrow;
      } catch (e) {
        throw ApiException(
          'Failed to load language features catalog: ${e.toString()}',
        );
      } finally {
        _featuresInFlight.remove(key);
      }
    }();
    _featuresInFlight[key] = task;
    return task;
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

  /// Begin or continue a reading segment (authenticated users only; no-op on failure).
  static Future<void> readingStart({required int grammarArticleId}) async {
    if (grammarArticleId <= 0) return;
    try {
      await ApiClient().post(
        '/grammar-catalog/articles/$grammarArticleId/reading/start',
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
    }
  }

  /// End the current reading segment (authenticated users only; no-op on failure).
  static Future<void> readingStop({required int grammarArticleId}) async {
    if (grammarArticleId <= 0) return;
    try {
      await ApiClient().post(
        '/grammar-catalog/articles/$grammarArticleId/reading/stop',
      );
    } on AuthenticationException {
      return;
    } on ApiException {
      return;
    } catch (_) {
      return;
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
}
