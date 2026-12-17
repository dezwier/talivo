import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/filter_sheet_header_count.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../support/pump_app.dart';
import '../support/filter_fixtures.dart';

void main() {
  testWidgets('from-total stays on the catalog size when preview varies',
      (tester) async {
    final en = lookupAppLocalizations(const Locale('en'));
    var previewCalls = 0;

    await pumpLocalizedApp(
      tester,
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: Scaffold(
          body: FilterSheet(
            filterState: StubFilterState(),
            onApplyFilters: ({
              Set<int>? topicIds,
              bool? showLemmasWithoutTopic,
              Set<String>? learningStatus,
              Set<String>? cardKinds,
              Set<String>? wordTypes,
            }) {},
            topics: [
              Topic(
                id: 1,
                name: 'A1 Vocab',
                createdByUserId: 1,
                visibility: 'public',
                wordType: 'words',
                userTopicOwner: true,
              ),
            ],
            userId: 1,
            appliedCountFiltered: 80,
            appliedCountTotal: 1200,
            hideHeaderCountsUntilFirstPreview: true,
            fetchCountPreview: (PendingFilterSnapshot pending) async {
              previewCalls += 1;
              return (filtered: 12, total: 21, scriptCards: null, scripts: 1);
            },
          ),
        ),
      ),
      scaffold: false,
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(previewCalls, greaterThan(0));
    expect(find.text(en.filterSheetCountPair(12, 1200)), findsOneWidget);
    expect(find.text(en.filterSheetCountPair(12, 21)), findsNothing);
    expect(find.text(en.filterSheetCountPair(80, 1200)), findsNothing);
  });

  testWidgets('words in two scripts: the header adds the cards per script',
      (tester) async {
    final en = lookupAppLocalizations(const Locale('en'));

    Future<void> pumpWith(FilterSheetCount preview) async {
      await pumpLocalizedApp(
        tester,
        ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: Scaffold(
            body: FilterSheet(
              filterState: StubFilterState(),
              onApplyFilters: ({
                Set<int>? topicIds,
                bool? showLemmasWithoutTopic,
                Set<String>? learningStatus,
                Set<String>? cardKinds,
                Set<String>? wordTypes,
              }) {},
              topics: const [],
              userId: 1,
              appliedCountTotal: 1200,
              hideHeaderCountsUntilFirstPreview: true,
              fetchCountPreview: (PendingFilterSnapshot pending) async =>
                  preview,
            ),
          ),
        ),
        scaffold: false,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    await pumpWith((filtered: 100, total: 1200, scriptCards: 200, scripts: 2));
    expect(find.text(en.filterSheetCountPair(100, 1200)), findsOneWidget);
    expect(find.text(en.filterSheetScriptCards(200, 2)), findsOneWidget);

    // One script chosen: a card per word, nothing to add.
    await tester.pumpWidget(const SizedBox());
    await pumpWith((filtered: 100, total: 1200, scriptCards: 100, scripts: 1));
    expect(find.text(en.filterSheetCountPair(100, 1200)), findsOneWidget);
    expect(find.textContaining('scripts'), findsNothing);
  });
}
