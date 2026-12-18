/// True when two Cards page-1 payloads show different cards: another total,
/// or other concepts (or another order) on the page.
bool firstPageDiffers(Map<String, dynamic> a, Map<String, dynamic> b) {
  int? total(Map<String, dynamic> p) => (p['total'] as num?)?.toInt();
  List<int> ids(Map<String, dynamic> p) => [
        for (final item in (p['items'] as List<dynamic>? ?? const <dynamic>[]))
          if (item is Map && item['concept_id'] is num)
            (item['concept_id'] as num).toInt(),
      ];
  if (total(a) != total(b)) return true;
  final idsA = ids(a);
  final idsB = ids(b);
  if (idsA.length != idsB.length) return true;
  for (var i = 0; i < idsA.length; i++) {
    if (idsA[i] != idsB[i]) return true;
  }
  return false;
}
