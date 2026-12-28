import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

void main() {
  group('GenerateFlashcardsScreen', () {
    test('screen type exists', () {
      expect(const GenerateFlashcardsScreen(kind: CardKind.words), isNotNull);
    });
  });
}
