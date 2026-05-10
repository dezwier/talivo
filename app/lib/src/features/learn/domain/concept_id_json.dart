Object? conceptIdFromJson(Map<String, dynamic> conceptJson) {
  return conceptJson['id'] ?? conceptJson['concept_id'];
}

int? conceptIdAsIntFromJson(Map<String, dynamic> conceptJson) {
  final rawId = conceptIdFromJson(conceptJson);
  if (rawId is int) {
    return rawId;
  }
  if (rawId is String) {
    return int.tryParse(rawId);
  }
  return null;
}

bool conceptIdsEqual(Object? left, Object? right) {
  if (left == null || right == null) {
    return false;
  }
  return left.toString() == right.toString();
}

extension ConceptIdJsonMapX on Map<String, dynamic> {
  Object? get conceptId => conceptIdFromJson(this);
  int? get conceptIdAsInt => conceptIdAsIntFromJson(this);
}
