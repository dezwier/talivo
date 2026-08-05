import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';

void main() {
  test('CreateConceptResult can carry warningMessage with partial conceptIds', () {
    final result = CreateConceptResult(
      success: true,
      conceptId: 10,
      conceptIds: const [10, 11],
      warningMessage: 'Failed to create concept',
    );
    expect(result.success, isTrue);
    expect(result.conceptIds, [10, 11]);
    expect(result.warningMessage, isNotNull);
    // UI uses this combination to avoid wiping uncreated slots.
    expect(
      result.warningMessage != null &&
          (result.conceptIds?.length ?? 0) > 0,
      isTrue,
    );
  });
}
