import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/presentation/screens/cards_screen.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/create_topic_drawer.dart';
import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
import '../../support/mock_api.dart';

void main() {
  final api = MockApi();

  setUpAll(loadRoboto);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  for (final kind in CardKind.values) {
    testWidgets('a deck made from the Create chips of ${kind.name} is one of ${kind.name}', (tester) async {
      await openWithDecks(tester, kind, CardsScreen(kind: kind, isCurrentTab: true));
      await pumpHubFrames(tester);
      await tester.tap(find.byTooltip('Create'));
      await pumpHubFrames(tester);

      await tester.tap(find.text('New Deck'));
      await pumpHubFrames(tester);
      final drawer = find.byType(CreateTopicDrawer);
      await tester.enterText(find.descendant(of: drawer, matching: find.byType(TextField)).at(1), 'Kitchen');
      final create = find.descendant(of: drawer, matching: find.byType(ElevatedButton));
      await tester.ensureVisible(create);
      await tester.tap(create);
      await pumpHubFrames(tester);

      final sent = api.bodiesTo('/topics').single;
      expect(sent['name'], 'Kitchen');
      expect(sent['word_type'], kind.apiValue);
      await closeApp(tester);
    });
  }
}
