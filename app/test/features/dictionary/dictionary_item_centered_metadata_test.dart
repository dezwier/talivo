import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_centered_metadata.dart';

void main() {
  testWidgets('centered metadata shows topic · word type', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DictionaryItemCenteredConceptMetadata(
            chrome: DictionaryConceptChrome(
              conceptId: 1,
              topics: <Map<String, dynamic>>[
                {'name': 'A1 Vocab'},
              ],
              wordType: 'noun',
            ),
            showTopicIcons: true,
            includeTutorialWrappers: false,
          ),
        ),
      ),
    );

    expect(find.text('A1 Vocab · Noun'), findsOneWidget);
  });

  testWidgets('centered metadata omits POS when word type is missing',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DictionaryItemCenteredConceptMetadata(
            chrome: DictionaryConceptChrome(
              conceptId: 1,
              topics: <Map<String, dynamic>>[
                {'name': 'My sentences'},
              ],
            ),
            showTopicIcons: true,
            includeTutorialWrappers: false,
          ),
        ),
      ),
    );

    expect(find.text('My sentences'), findsOneWidget);
    expect(find.textContaining(' · '), findsNothing);
  });
}
