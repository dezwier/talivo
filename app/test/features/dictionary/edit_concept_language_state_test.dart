import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/edit_concept_controller.dart';

void main() {
  group('LanguageLemmaEditState dirty detection', () {
    LanguageLemmaEditState buildState({
      required bool autogenerate,
      required String original,
      required String current,
    }) {
      return LanguageLemmaEditState(
        languageCode: 'en',
        cardId: 1,
        autogenerate: autogenerate,
        scriptStates: [
          ScriptLemmaEditState(
            scriptCode: 'Latn',
            scriptName: 'Latin',
            scriptType: 'alphabet',
            isDefault: true,
            learningOrder: 0,
            textController: TextEditingController(text: current),
            originalText: original,
          ),
        ],
      );
    }

    test('phraseChanged is true when lemma text differs from original', () {
      final state = buildState(
        autogenerate: false,
        original: 'hello',
        current: 'hola',
      );
      expect(state.phraseChanged, isTrue);
      expect(state.autogenerate, isFalse);
      for (final script in state.scriptStates) {
        script.textController.dispose();
      }
    });

    test('phraseChanged is false when text matches original', () {
      final state = buildState(
        autogenerate: true,
        original: 'hello',
        current: 'hello',
      );
      expect(state.phraseChanged, isFalse);
      for (final script in state.scriptStates) {
        script.textController.dispose();
      }
    });
  });
}
