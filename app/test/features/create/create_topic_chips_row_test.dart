import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/create/presentation/widgets/create_topic_chips_row.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

Topic _topic({
  required int id,
  required String name,
  String icon = '🚲',
}) {
  return Topic(
    id: id,
    name: name,
    icon: icon,
    createdByUserId: 1,
  );
}

void main() {
  Widget wrap(List<Topic> topics, {Set<int> selected = const {}}) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SizedBox(
          width: 360,
          child: CreateTopicChipsRow(
            topics: topics,
            selectedTopicIds: selected,
            isLoading: false,
            enabled: true,
            onTopicPressed: (_) {},
            onAddTopicPressed: () {},
            onManagePressed: () {},
          ),
        ),
      ),
    );
  }

  testWidgets('fewer than 4 decks stay in one row', (tester) async {
    await tester.pumpWidget(wrap([
      _topic(id: 1, name: 'Travel'),
      _topic(id: 2, name: 'Home', icon: '🏠'),
      _topic(id: 3, name: 'Food', icon: '🌮'),
    ]));

    expect(find.text('New Deck'), findsOneWidget);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(Wrap), findsNothing);
  });

  testWidgets('4 or more decks use two horizontal rows', (tester) async {
    await tester.pumpWidget(wrap([
      _topic(id: 1, name: 'Travel'),
      _topic(id: 2, name: 'Home', icon: '🏠'),
      _topic(id: 3, name: 'Food', icon: '🌮'),
      _topic(id: 4, name: 'Work', icon: '💼'),
      _topic(id: 5, name: 'Nature', icon: '⛰️'),
    ], selected: const {
      1
    }));

    expect(find.text('New Deck'), findsOneWidget);
    // Manage is an icon chip (tune), not a text label.
    expect(find.byIcon(Icons.tune), findsOneWidget);
    expect(find.text('Travel'), findsOneWidget);
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    final wrapWidget = tester.widget<Wrap>(find.byType(Wrap));
    expect(wrapWidget.direction, Axis.vertical);
    final scrollable = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    expect(scrollable.scrollDirection, Axis.horizontal);
  });

  testWidgets('long-pressing a topic tile notifies the callback',
      (tester) async {
    Topic? longPressed;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: CreateTopicChipsRow(
              topics: [_topic(id: 1, name: 'Travel')],
              selectedTopicIds: const {},
              isLoading: false,
              enabled: true,
              onTopicPressed: (_) {},
              onTopicLongPressed: (topic) => longPressed = topic,
              onAddTopicPressed: () {},
              onManagePressed: () {},
            ),
          ),
        ),
      ),
    );

    await tester.longPress(find.text('Travel'));
    expect(longPressed?.id, 1);
  });
}
