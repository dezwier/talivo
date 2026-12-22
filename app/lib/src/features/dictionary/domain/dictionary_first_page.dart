/// True when two Cards page-1 payloads show different cards: another total,
/// other concepts (or another order) on the page, or lemmas in other languages
/// on a card (made since the page was cached).
bool firstPageDiffers(Map<String, dynamic> a, Map<String, dynamic> b) {
  int? total(Map<String, dynamic> p) => (p['total'] as num?)?.toInt();
  List<String> cards(Map<String, dynamic> p) => [
        for (final item in (p['items'] as List<dynamic>? ?? const <dynamic>[]))
          if (item is Map && item['concept_id'] is num)
            '${item['concept_id']}:${_lemmaLanguages(item).join(',')}',
      ];
  if (total(a) != total(b)) return true;
  final cardsA = cards(a);
  final cardsB = cards(b);
  if (cardsA.length != cardsB.length) return true;
  for (var i = 0; i < cardsA.length; i++) {
    if (cardsA[i] != cardsB[i]) return true;
  }
  return false;
}

List<String> _lemmaLanguages(Map<dynamic, dynamic> item) => [
      for (final lemma in (item['lemmas'] as List<dynamic>? ?? const <dynamic>[]))
        if (lemma is Map) '${lemma['language_code']}',
    ]..sort();
