/// CEFR level vocabulary shared by the course path, its filters, and storage.
const kCourseCefrOrder = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

String courseNormalizeCefr(String cefr) => cefr.trim().toUpperCase();

int courseCefrOrderIndex(String cefr) {
  final normalized = courseNormalizeCefr(cefr);
  final index = kCourseCefrOrder.indexOf(normalized);
  if (index >= 0) return index;
  return 1000 + (normalized.isEmpty ? 0 : normalized.codeUnitAt(0));
}
