import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/common_widgets/pending_filter_snapshot.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/learning_status.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _StubFilterState implements FilterState {
  @override
  Set<int> get selectedTopicIds => {1};

  @override
  bool get showLemmasWithoutTopic => true;

  @override
  Set<String> get selectedLearningStatus =>
      Set<String>.from(kAllLearningStatuses);

  @override
  Set<String> get selectedCardKinds => Set<String>.from(kAllCardKinds);

  @override
  Set<String> get selectedWordTypes => Set<String>.from(kAllConceptWordTypes);
}

void main() {
  testWidgets('from-total stays on the catalog size when preview varies',
      (tester) async {
    final en = lookupAppLocalizations(const Locale('en'));
    var previewCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: Scaffold(
            body: FilterSheet(
              filterState: _StubFilterState(),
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
                return (filtered: 12, total: 21);
              },
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(previewCalls, greaterThan(0));
    expect(find.text(en.filterSheetCountPair(12, 1200)), findsOneWidget);
    expect(find.text(en.filterSheetCountPair(12, 21)), findsNothing);
    expect(find.text(en.filterSheetCountPair(80, 1200)), findsNothing);
  });
}
