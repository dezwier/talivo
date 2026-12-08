import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/filter_interface.dart';
import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../support/pump_app.dart';
import '../support/filter_fixtures.dart';

Widget _sheet({required FilterState filterState}) {
  return localizedApp(
    ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      child: Scaffold(
        body: FilterSheet(
          filterState: filterState,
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
        ),
      ),
    ),
    scaffold: false,
  );
}

void main() {
  testWidgets('POS row sits between topics and status when Words is on',
      (tester) async {
    await tester.pumpWidget(_sheet(filterState: StubFilterState()));
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    final topicY = tester.getTopLeft(find.text('A1 Vocab')).dy;
    final posY =
        tester.getTopLeft(find.text(l10n.filterWordTypeSectionLabel)).dy;
    final statusY =
        tester.getTopLeft(find.text(l10n.filterStatusSectionLabel)).dy;

    expect(topicY, lessThan(posY));
    expect(posY, lessThan(statusY));
    expect(find.byKey(const ValueKey('filter_word_type_noun')), findsOneWidget);
  });

  testWidgets('POS row is hidden when only Sentences is selected',
      (tester) async {
    await tester.pumpWidget(
      _sheet(
        filterState: StubFilterState(cardKinds: {'sentences'}),
      ),
    );
    await tester.pumpAndSettle();

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.filterWordTypeSectionLabel), findsNothing);
    expect(find.byKey(const ValueKey('filter_word_type_noun')), findsNothing);
    expect(find.text(l10n.filterStatusSectionLabel), findsOneWidget);
  });

  testWidgets(
      'turning Words off hides POS without requiring a rebuild of prefs',
      (tester) async {
    await tester.pumpWidget(_sheet(filterState: StubFilterState()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('filter_word_type_noun')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('filter_type_words')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('filter_word_type_noun')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('filter_type_words')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('filter_word_type_noun')), findsOneWidget);
  });
}
