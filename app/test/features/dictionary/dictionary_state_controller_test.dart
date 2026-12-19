import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_state_controller.dart';

void main() {
  test('updateLemmasForConcept keeps row index', () {
    final controller = DictionaryStateController();
    controller.setItems([
      PairedDictionaryItem(
        conceptId: 1,
        conceptTerm: 'A',
        conceptAttribution: 'old',
      ),
      PairedDictionaryItem(conceptId: 2, conceptTerm: 'B'),
      PairedDictionaryItem(conceptId: 3, conceptTerm: 'C'),
    ]);

    controller.updateLemmasForConcept(
      1,
      PairedDictionaryItem(
        conceptId: 1,
        conceptTerm: 'A',
        conceptAttribution: 'new',
        photoCreatedAt: DateTime(2024, 1, 2),
      ),
    );

    expect(
      controller.pairedItems.map((e) => e.conceptId).toList(),
      [1, 2, 3],
    );
    expect(controller.pairedItems.first.conceptAttribution, 'new');
    expect(controller.pairedItems.first.photoCreatedAt, DateTime(2024, 1, 2));
  });

  test('a deleted card leaves the list and the count; the page stays', () {
    final controller = DictionaryStateController();
    controller.setItems([
      PairedDictionaryItem(conceptId: 1, conceptTerm: 'A'),
      PairedDictionaryItem(conceptId: 2, conceptTerm: 'B'),
    ]);
    controller.setPagination(3, 45, true);

    controller.removeItemByConceptId(1);
    expect(controller.pairedItems.map((e) => e.conceptId), [2]);
    expect(controller.totalItems, 44);
    expect(controller.currentPage, 3);

    controller.removeItemByConceptId(99);
    expect(controller.totalItems, 44, reason: 'not listed: nothing to take off');
  });
}
