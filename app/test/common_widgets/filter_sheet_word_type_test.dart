import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/features/shared/domain/concept_word_type.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../support/pump_app.dart';
import '../support/filter_fixtures.dart';

Widget _sheet({
  required FilterState filterState,
  void Function(Set<String>? wordTypes)? onWordTypes,
}) {
  return localizedApp(
    ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      child: Scaffold(
        body: FilterSheet(
          filterState: filterState,
          onApplyFilters: ({
            Set<int>? topicIds,
            bool? showLemmasWithoutTopic,
            Set<String>? cardKinds,
            Set<String>? wordTypes,
          }) =>
              onWordTypes?.call(wordTypes),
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
        ),
      ),
    ),
    scaffold: false,
  );
}

void main() {
  testWidgets('the sheet has no words/sentences, POS or status row', (tester) async {
    await tester.pumpWidget(_sheet(filterState: StubFilterState()));
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.filterWordTypeSectionLabel), findsNothing);
    expect(find.byKey(const ValueKey('filter_word_type_noun')), findsNothing);
    expect(find.byKey(const ValueKey('filter_status_new')), findsNothing);
    expect(find.text(l10n.filterTypeSectionLabel), findsNothing);
    expect(find.byKey(const ValueKey('filter_type_words')), findsNothing);
    expect(find.byKey(const ValueKey('filter_type_sentences')), findsNothing);
  });

  testWidgets(
      'closing the sheet takes every word type, also over a saved subset',
      (tester) async {
    Set<String>? applied;
    await tester.pumpWidget(
      _sheet(
        filterState: StubFilterState(wordTypes: {'noun'}),
        onWordTypes: (wordTypes) => applied = wordTypes,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(applied, kAllConceptWordTypes);
  });
}
