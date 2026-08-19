import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

void main() {
  test('cardKindsParam returns null when all or none selected', () {
    expect(cardKindsParam(<String>{}), isNull);
    expect(cardKindsParam(Set<String>.from(kAllCardKinds)), isNull);
  });

  test('cardKindsParam serializes a subset', () {
    expect(cardKindsParam({'words'}), 'words');
    expect(cardKindsParam({'sentences', 'words'}), isNull);
    expect(cardKindsParam({'sentences'}), 'sentences');
  });
}
