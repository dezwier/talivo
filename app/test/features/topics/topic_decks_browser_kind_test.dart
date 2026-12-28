import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/topics/presentation/helpers/topic_decks_browser_cache.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/community_decks_drawer.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/topic_section_card.dart';
import '../../support/create_harness.dart';
import '../../support/mock_api.dart';

void main() {
  final api = MockApi();

  setUpAll(loadRoboto);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
    TopicDecksBrowserCache.clear();
  });

  for (final kind in CardKind.values) {
    testWidgets('the decks drawer of ${kind.name} asks for and shows that kind only', (tester) async {
      api.decks = [
        {'id': 5, 'name': 'Shared deck', 'created_by_user_id': 8, 'visibility': 'public', 'word_type': kind.apiValue},
      ];

      await openWithDecks(tester, kind, Scaffold(body: CommunityDecksDrawer(kind: kind)));

      Iterable<String?> asked(String path, {String? onlyPublic}) => api.requests
          .where((r) => r.url.path.endsWith(path) && r.url.queryParameters['only_public'] == onlyPublic)
          .map((r) => r.url.queryParameters['word_type']);
      expect(asked('/topics', onlyPublic: 'true'), [kind.apiValue]);
      expect(asked('/topics/your-islands'), [kind.apiValue]);
      final headers = tester.widgetList<TopicSectionCard>(find.byType(TopicSectionCard)).map((c) => c.header);
      expect(headers.whereType<String>(), [kind == CardKind.words ? 'Words' : 'Sentences']);
      await closeApp(tester);
    });
  }
}
