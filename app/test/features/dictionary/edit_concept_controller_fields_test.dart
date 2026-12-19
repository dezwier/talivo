import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';

void main() {
  test('a cleared description or attribution is sent as "" (the API clears it)', () {
    expect(EditConceptController.editedField('', 'A small house'), '');
    expect(EditConceptController.editedField('   ', 'Photo: Ann'), '');
  });

  test('a changed field is sent trimmed', () {
    expect(EditConceptController.editedField('  A big house ', 'A small house'),
        'A big house');
    expect(EditConceptController.editedField('New', null), 'New');
  });

  test('an unchanged field is left out', () {
    expect(EditConceptController.editedField('A small house ', 'A small house'),
        isNull);
    expect(EditConceptController.editedField('', null), isNull);
    expect(EditConceptController.editedField(' ', ''), isNull);
  });
}
