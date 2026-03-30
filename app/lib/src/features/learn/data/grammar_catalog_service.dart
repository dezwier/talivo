import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

/// One grammar catalog feature (e.g. YAML entry), returned from `/grammar-catalog`.
class GrammarCatalogFeature {
  GrammarCatalogFeature({
    required this.id,
    required this.name,
    required this.articleTitle,
    required this.articleDescription,
    required this.cefr,
    required this.lemmaCount,
    this.step,
  });

  final int id;
  final String name;
  final String articleTitle;
  final String articleDescription;
  final String cefr;
  final int lemmaCount;
  final int? step;

  factory GrammarCatalogFeature.fromJson(Map<String, dynamic> json) {
    return GrammarCatalogFeature(
      id: json['id'] as int,
      name: (json['name'] as String? ?? '').trim(),
      articleTitle: (json['article_title'] as String? ?? '').trim(),
      articleDescription: (json['article_description'] as String? ?? '').trim(),
      cefr: (json['cefr'] as String? ?? '').trim(),
      lemmaCount: (json['lemma_count'] as int?) ?? 0,
      step: json['step'] as int?,
    );
  }
}

class GrammarTaggedLemma {
  GrammarTaggedLemma({
    required this.lemmaId,
    required this.conceptId,
    required this.term,
    required this.languageCode,
  });

  final int lemmaId;
  final int conceptId;
  final String term;
  final String languageCode;

  factory GrammarTaggedLemma.fromJson(Map<String, dynamic> json) {
    return GrammarTaggedLemma(
      lemmaId: json['lemma_id'] as int,
      conceptId: json['concept_id'] as int,
      term: (json['term'] as String? ?? '').trim(),
      languageCode: (json['language_code'] as String? ?? '').trim(),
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
    required this.title,
    required this.description,
    required this.text,
  });

  final String title;
  final String description;
  final String text;

  factory GrammarArticle.fromJson(Map<String, dynamic> json) {
    return GrammarArticle(
      title: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      text: (json['text'] as String? ?? '').trim(),
    );
  }
}

class GrammarCatalogService {
  /// Fetch grammar catalog features for the user's learning language.
  ///
  /// Returns features sorted by `step` (YAML order).
  static Future<List<GrammarCatalogFeature>> getFeatures({
    required String learningLanguageCode,
    required String nativeLanguageCode,
  }) async {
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
          .map((e) => GrammarCatalogFeature.fromJson(e as Map<String, dynamic>))
          .toList();
    } on ApiException {
      rethrow;
    } catch (e) {
      throw ApiException('Failed to load grammar catalog: ${e.toString()}');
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
}

