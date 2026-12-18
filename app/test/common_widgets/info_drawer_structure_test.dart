import 'package:archipelago/src/common_widgets/info_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/pump_app.dart';

/// Every section open, so all the drawer's text is on screen.
const _all = {
  InfoDrawerSectionId.mission,
  InfoDrawerSectionId.science,
  InfoDrawerSectionId.ipa,
  InfoDrawerSectionId.language,
  InfoDrawerSectionId.cards,
  InfoDrawerSectionId.learn,
  InfoDrawerSectionId.theory,
  InfoDrawerSectionId.profile,
};

Future<void> _pumpDrawer(WidgetTester tester, {required bool showTheory}) async {
  final scroll = ScrollController();
  addTearDown(scroll.dispose);
  await pumpLocalizedApp(
    tester,
    InfoDrawer(
      scrollController: scroll,
      expandedSectionKeys: _all,
      onExpandedSectionKeysChanged: (_) {},
      showTheory: showTheory,
    ),
    size: const Size(420, 9000),
  );
  await tester.pumpAndSettle();
}

/// The section titles under Structure, top to bottom.
List<String> _structure(WidgetTester tester) {
  final titles = tester
      .widgetList<ExpansionTile>(find.byType(ExpansionTile))
      .map((tile) => (tile.title as Text).data!)
      .toList();
  return titles.sublist(titles.indexOf('Language'));
}

void main() {
  testWidgets('Structure follows the tab bar: the language, Cards, Learn, Profile', (tester) async {
    await _pumpDrawer(tester, showTheory: false);

    expect(_structure(tester), ['Language', 'Cards', 'Learn', 'Profile'],
        reason: 'Create is the + on Cards and Course is Learn in Theory: neither is a tab');
    expect(find.textContaining('flag in the tab bar'), findsOneWidget);
  });

  testWidgets('without a course for the language pair, nothing mentions Theory', (tester) async {
    await _pumpDrawer(tester, showTheory: false);

    expect(find.textContaining('Theory'), findsNothing);
    expect(find.textContaining('theory'), findsNothing);
    expect(find.textContaining('grammar cards'), findsNothing);
  });

  testWidgets('with a course, Theory sits after Learn and says how to get there', (tester) async {
    await _pumpDrawer(tester, showTheory: true);

    expect(_structure(tester), ['Language', 'Cards', 'Learn', 'Theory', 'Profile']);
    final help = tester.widget<Text>(find.textContaining('from Vocabulary to Theory')).data!;
    expect(help, contains('board of small grammar cards'));
    expect(help, contains('Tap a square to read its card'));
    expect(help, contains('theory cards you learned'));
  });

  testWidgets('Cards explains its three round buttons; export lives in a deck', (tester) async {
    await _pumpDrawer(tester, showTheory: false);

    expect(find.textContaining('three round buttons'), findsOneWidget);
    expect(find.text('Filter button'), findsOneWidget);
    expect(find.text('Learning / Testing button'), findsOneWidget);
    expect(find.text('Create button (+)'), findsOneWidget);
    expect(find.text('Export button'), findsNothing, reason: 'the Cards tab has no export button');
    expect(find.textContaining('export it to a printable PDF'), findsOneWidget);
    expect(find.textContaining('photo from your gallery'), findsOneWidget);
  });

  testWidgets('Profile names what is there now', (tester) async {
    await _pumpDrawer(tester, showTheory: false);

    final profile = tester.widget<Text>(find.textContaining('exercise calendar')).data!;
    expect(profile, contains('trophies'));
    expect(profile, contains('printable PDFs'));
  });
}
