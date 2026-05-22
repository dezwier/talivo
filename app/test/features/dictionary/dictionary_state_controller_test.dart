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
}
