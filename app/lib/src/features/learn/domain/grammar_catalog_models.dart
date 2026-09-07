import 'package:archipelago/src/features/learn/domain/grammar_article_quiz.dart';

/// Title-case the last dotted YAML name segment when no LLM title exists.
String grammarCatalogFallbackTitle(String featureName) {
  final parts = [
    for (final part in featureName.split('.'))
      if (part.trim().isNotEmpty)
        part.trim().replaceAll(RegExp(r'[_-]+'), ' ').trim(),
  ].where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  return parts.last.split(RegExp(r'\s+')).map((word) {
    if (word.isEmpty) return word;
    final lower = word.toLowerCase();
    return '${lower[0].toUpperCase()}${lower.substring(1)}';
  }).join(' ');
}

/// One language-features catalog feature (e.g. YAML entry), returned from `/grammar-catalog`.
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
/// Localized grammar article content, returned from `/grammar-catalog/{id}/article`.
class GrammarArticle {
  GrammarArticle({
    required this.id,
    required this.title,
    required this.description,
    required this.text,
    this.totalReadSeconds = 0,
    this.articleRead = false,
    this.quiz = GrammarArticleQuiz.empty,
  });

  final int id;
  final String title;
  final String description;
  final String text;
  final int totalReadSeconds;
  final bool articleRead;
  final GrammarArticleQuiz quiz;

  factory GrammarArticle.fromJson(Map<String, dynamic> json) {
    return GrammarArticle(
      id: (json['id'] as int?) ?? 0,
      title: (json['title'] as String? ?? '').trim(),
      description: (json['description'] as String? ?? '').trim(),
      text: (json['text'] as String? ?? '').trim(),
      totalReadSeconds: (json['total_read_seconds'] as int?) ?? 0,
      articleRead: json['article_read'] as bool? ?? false,
      quiz: GrammarArticleQuiz.fromJson(json['quiz']),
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
      quiz: quiz,
    );
  }

  String headingTitle(GrammarCatalogFeature? feature) {
    if (title.trim().isNotEmpty) return title.trim();
    return feature?.displayTitle ?? '';
  }
}
class GrammarCatalogList {
  GrammarCatalogList({
    required this.features,
    this.catalogModel,
    this.latestCatalogModel,
    this.catalogModels = const [],
    this.updateAvailable = false,
  });

  final List<GrammarCatalogFeature> features;
  final String? catalogModel;
  final String? latestCatalogModel;
  final List<String> catalogModels;
  final bool updateAvailable;

  factory GrammarCatalogList.fromJson(Map<String, dynamic> json) {
    final featuresJson = json['features'] as List<dynamic>? ?? const [];
    final modelsJson = json['catalog_models'] as List<dynamic>? ?? const [];
    return GrammarCatalogList(
      features: featuresJson
          .map((e) => GrammarCatalogFeature.fromJson(e as Map<String, dynamic>))
          .toList(),
      catalogModel: json['catalog_model'] as String?,
      latestCatalogModel: json['latest_catalog_model'] as String?,
      catalogModels: modelsJson.map((e) => e.toString()).toList(),
      updateAvailable: json['update_available'] as bool? ?? false,
    );
  }
}
class GrammarPracticeSession {
  const GrammarPracticeSession({
    required this.status,
    this.questions = const [],
  });

  final String status;
  final List<GrammarArticleQuizQuestion> questions;

  bool get isReady => status == 'ready' && questions.isNotEmpty;
  bool get isGenerating => status == 'generating';
  bool get isExhausted => status == 'exhausted';

  factory GrammarPracticeSession.fromJson(Map<String, dynamic> json) {
    final questionsJson = json['questions'] as List<dynamic>? ?? const [];
    return GrammarPracticeSession(
      status: (json['status'] as String? ?? '').trim(),
      questions: [
        for (final item in questionsJson)
          if (item is Map<String, dynamic>)
            GrammarArticleQuizQuestion.fromJson(item),
      ],
    );
  }
}
