import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_language_tracks.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const _progress = CefrProgress(
  languageCode: 'lt',
  vocabulary: CefrTrackProgress(
    kind: CefrTrackKind.vocabulary,
    value: 700,
    level: 'A1',
    nextLevel: 'A2',
    nextThreshold: 1000,
  ),
  theory: CefrTrackProgress(
    kind: CefrTrackKind.theory,
    value: 250,
    nextLevel: 'A1',
    nextThreshold: 1000,
  ),
  communication: CefrTrackProgress(
    kind: CefrTrackKind.communication,
    value: 3400,
    level: 'B1',
    nextLevel: 'B2',
    nextThreshold: 4000,
  ),
);

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('shows one language and its three tracks', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const LearningLanguageTracks(
          languageCode: 'lt',
          languageName: 'Lithuanian',
          progress: _progress,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lithuanian'), findsOneWidget);
    expect(find.byType(LanguageFlagWidget), findsOneWidget);
    expect(find.byType(CefrProgressTrackContent), findsNWidgets(3));

    // Flag and all three tracks live in one card.
    expect(find.byType(CefrCardChrome), findsOneWidget);

    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(find.text(l10n.cefrTrackTheoryTitle), findsOneWidget);
    expect(find.text(l10n.cefrTrackCommunicationTitle), findsOneWidget);

    // Each track keeps its own level, so the three badges differ.
    expect(find.text('A1'), findsOneWidget);
    expect(find.text(kCefrNoLevelLabel), findsOneWidget);
    expect(find.text('B1'), findsOneWidget);
  });

  testWidgets('tracks follow the language, in screen order', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const LearningLanguageTracks(
          languageCode: 'lt',
          languageName: 'Lithuanian',
          progress: _progress,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final languageY = tester.getTopLeft(find.text('Lithuanian')).dy;
    final vocabularyY =
        tester.getTopLeft(find.text(l10n.cefrTrackVocabularyTitle)).dy;
    final theoryY = tester.getTopLeft(find.text(l10n.cefrTrackTheoryTitle)).dy;
    final communicationY =
        tester.getTopLeft(find.text(l10n.cefrTrackCommunicationTitle)).dy;

    expect(languageY, lessThan(vocabularyY));
    expect(vocabularyY, lessThan(theoryY));
    expect(theoryY, lessThan(communicationY));
  });

  testWidgets('long-press on the language offers deleting its progress',
      (tester) async {
    String? deleted;
    await tester.pumpWidget(
      _wrap(
        LearningLanguageTracks(
          languageCode: 'lt',
          languageName: 'Lithuanian',
          progress: _progress,
          onDeleteLanguageProgress: (code) async {
            deleted = code;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    AnimatedOpacity overlay() => tester.widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byIcon(Icons.delete_outline_rounded),
            matching: find.byType(AnimatedOpacity),
          ),
        );

    expect(overlay().opacity, 0);
    await tester.longPress(find.text('Lithuanian'));
    await tester.pumpAndSettle();
    expect(overlay().opacity, 1);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.commonDeleteButton).last);
    await tester.pumpAndSettle();

    expect(deleted, 'lt');

    // Let the confirmation snackbar expire so no timer outlives the tree.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
  });

  testWidgets('renders the chrome while the first load runs', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const LearningLanguageTracks(
          languageCode: 'lt',
          languageName: 'Lithuanian',
          isLoading: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CefrProgressTrackContent), findsNWidgets(3));
    expect(find.text(kCefrNoLevelLabel), findsNWidgets(3));
  });
}
