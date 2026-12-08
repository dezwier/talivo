import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';

/// A step on the course path: "Article <id>" / "Desc <id>", no lemmas.
GrammarCatalogFeature pathFeature({
  required int id,
  required String cefr,
  int? step,
  bool articleRead = false,
  String name = 'phonology.example',
  String? articleTitle,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: name,
    articleTitle: articleTitle ?? 'Article $id',
    articleDescription: 'Desc $id',
    cefr: cefr,
    lemmaCount: 0,
    step: step,
    articleRead: articleRead,
  );
}

/// An A1 syntax article titled [title], at step [id].
GrammarCatalogFeature itemFeature({
  required int id,
  required String title,
  bool read = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'syntax.item_$id',
    articleTitle: title,
    articleDescription: '$title body',
    cefr: 'A1',
    lemmaCount: 0,
    step: id,
    articleRead: read,
  );
}

/// An article with one lemma, as the practice filter sees it.
GrammarCatalogFeature practiceFeature({
  required int id,
  required String cefr,
  bool read = true,
  bool favorite = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'feature.$id',
    articleTitle: 'Article $id',
    articleDescription: '',
    cefr: cefr,
    lemmaCount: 1,
    articleRead: read,
    articleFavorite: favorite,
  );
}

/// The "Definite articles" article (A1, step 1).
GrammarCatalogFeature articlesFeature({int id = 7}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'syntax.articles',
    articleTitle: 'Definite articles',
    articleDescription: 'How the article works.',
    cefr: 'A1',
    lemmaCount: 0,
    step: 1,
  );
}

/// A starred A1 article ("Starred article", step 1).
GrammarCatalogFeature starredFeature() {
  return GrammarCatalogFeature(
    id: 7,
    name: 'syntax.cases',
    articleTitle: 'Starred article',
    articleDescription: 'A saved grammar article',
    cefr: 'A1',
    lemmaCount: 0,
    step: 1,
    articleFavorite: true,
  );
}
