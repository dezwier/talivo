import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_widgets.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../support/pump_app.dart';
import '../support/filter_fixtures.dart';

Topic _pack(int id, String name) => Topic(
      id: id,
      name: name,
      createdByUserId: 1,
      visibility: 'public',
      wordType: 'words',
      userTopicOwner: true,
    );

void main() {
  testWidgets('packs of a level share one row that opens to the packs',
      (tester) async {
    final en = lookupAppLocalizations(const Locale('en'));

    await pumpLocalizedApp(
      tester,
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: Scaffold(
          body: FilterSheet(
            filterState: StubFilterState(), // deck 1 selected
            onApplyFilters: ({
              Set<int>? topicIds,
              bool? showLemmasWithoutTopic,
              Set<String>? learningStatus,
              Set<String>? cardKinds,
              Set<String>? wordTypes,
            }) {},
            topics: [
              _pack(2, 'A1.2 Vocab'),
              _pack(1, 'A1.1 Vocab'),
              _pack(3, 'A1.3 Vocab'),
              _pack(4, 'A2.1 Vocab'),
            ],
            userId: 1,
          ),
        ),
      ),
      scaffold: false,
    );
    await tester.pump();

    // One row for A1, the lone A2 pack on its own row.
    expect(find.text('A1'), findsOneWidget);
    expect(find.text(en.filterPackLevelPacksOn(1, 3)), findsOneWidget);
    expect(find.text('A1.2 Vocab'), findsNothing);
    expect(find.text('A2.1 Vocab'), findsOneWidget);

    // The level's caret is the rows' button, and every checkbox is in one column.
    expect(
      find.ancestor(
        of: find.byTooltip(en.filterPackLevelShowPacks),
        matching: find.byType(FilterSheetOpenTopicButton),
      ),
      findsOneWidget,
    );
    double checkboxX(String row) => tester
        .getCenter(find.descendant(
          of: find.ancestor(
            of: find.text(row),
            matching: find.byType(FilterSheetTopicRow),
          ),
          matching: find.byType(Checkbox),
        ))
        .dx;
    expect(checkboxX('A1'), checkboxX('A2.1 Vocab'));
    // A1 has a second line (its packs on): its checkbox and caret still share one middle.
    expect(
      tester
          .getCenter(find.descendant(
            of: find.ancestor(of: find.text('A1'), matching: find.byType(FilterSheetTopicRow)),
            matching: find.byType(Checkbox),
          ))
          .dy,
      tester.getCenter(find.byType(FilterSheetOpenTopicButton)).dy,
    );

    await tester.tap(find.byTooltip(en.filterPackLevelShowPacks));
    await tester.pump();
    expect(checkboxX('A1.1 Vocab'), checkboxX('A1'));
    expect(find.text('A1.1 Vocab'), findsOneWidget);
    expect(find.text('A1.2 Vocab'), findsOneWidget);
    expect(find.text('A1.3 Vocab'), findsOneWidget);

    await tester.tap(find.text('A1'));
    await tester.pump();
    expect(find.text(en.filterPackLevelPacksOn(3, 3)), findsOneWidget);

    await tester.tap(find.text('A1'));
    await tester.pump();
    expect(find.text(en.filterPackLevelPacksOn(0, 3)), findsOneWidget);
  });
}
