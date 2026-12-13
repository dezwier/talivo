import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/dictionary/domain/dictionary_concept_chrome.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_centered_metadata.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('centered metadata shows the topic without the word type',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      const DictionaryItemCenteredConceptMetadata(
        chrome: DictionaryConceptChrome(
          conceptId: 1,
          topics: <Map<String, dynamic>>[
            {'name': 'My sentences'},
          ],
          wordType: 'noun',
        ),
        showTopicIcons: true,
        includeTutorialWrappers: false,
      ),
    );

    expect(find.text('My sentences'), findsOneWidget);
    expect(find.textContaining(' · '), findsNothing);
  });
}
