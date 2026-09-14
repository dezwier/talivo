import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/common_widgets/language_flag_widget.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/learning_language_tracks.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

const _progress = CefrProgress(
  languageCode: 'lt',
  cefr: OverallCefrProgress(
    level: 'A2',
    nextLevel: 'B1',
    milestones: [
      CefrMilestone(kind: 'cards', current: 10, target: 50),
      CefrMilestone(kind: 'lessons', current: 4, target: 4, complete: true),
      CefrMilestone(kind: 'exercises', current: 12, target: 1000),
      CefrMilestone(kind: 'talks', current: 0, target: 1000),
    ],
  ),
  vocabulary: CefrTrackProgress(
    kind: CefrTrackKind.vocabulary,
    xp: 700,
    level: 8,
    xpIntoLevel: 40,
    xpToNext: 200,
    sources: [
      CefrXpSource(kind: 'learn_word_card', count: 12, xp: 240),
      CefrXpSource(kind: 'word_bin_advance', count: 20, xp: 200),
      CefrXpSource(kind: 'graduate_word', count: 8, xp: 240),
    ],
  ),
  theory: CefrTrackProgress(
    kind: CefrTrackKind.theory,
    xp: 250,
    level: 4,
    xpIntoLevel: 10,
    xpToNext: 90,
  ),
  communication: CefrTrackProgress(
    kind: CefrTrackKind.communication,
    xp: 3400,
    level: 20,
    xpIntoLevel: 10,
    xpToNext: 90,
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
    expect(find.byType(CefrSkillTrackTile), findsNWidgets(3));
    expect(find.byType(LinearProgressIndicator), findsNothing);

    // Flag and all three tracks live in one card.
    expect(find.byType(CefrCardChrome), findsOneWidget);

    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(find.text(l10n.cefrTrackTheoryTitle), findsOneWidget);
    expect(find.text(l10n.cefrTrackCommunicationTitle), findsOneWidget);

    expect(find.text('A2'), findsOneWidget);
    expect(find.text(l10n.cefrTrackLevel(8)), findsOneWidget);
    expect(find.text(l10n.cefrTrackLevel(4)), findsOneWidget);
    expect(find.text(l10n.cefrTrackLevel(20)), findsOneWidget);
  });

  testWidgets('the CEFR badge is vertically centered with the flag',
      (tester) async {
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

    final flag = tester.getRect(find.byType(LanguageFlagWidget));
    final badge = tester.getRect(find.byType(CefrLevelBadge));
    final card = tester.getRect(find.byType(CefrCardChrome));
    expect(flag.center.dy, closeTo(badge.center.dy, 2));
    expect(flag.right, lessThan(badge.left));
    expect(card.right - badge.right, lessThan(20));
  });

  testWidgets('the CEFR badge has no border', (tester) async {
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

    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(CefrLevelBadge),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((container.decoration as BoxDecoration).border, isNull);
  });

  testWidgets('the CEFR badge is larger than a skill level chip',
      (tester) async {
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

    final cefr = tester.getSize(find.byType(CefrLevelBadge));
    final skill = tester.getSize(find.byType(CefrSkillLevelBadge).first);
    expect(cefr.height, greaterThan(skill.height));

    final cefrText = tester.widget<Text>(find.text('A2'));
    final skillText = tester.widget<Text>(find.text(l10n.cefrTrackLevel(8)));
    expect(
      cefrText.style?.fontSize ?? 0,
      greaterThan(skillText.style?.fontSize ?? 0),
    );
  });

  testWidgets('Communication stays on one un-ellipsized line', (tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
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

    final label = find.text(l10n.cefrTrackCommunicationTitle);
    final text = tester.widget<Text>(label);
    expect(text.maxLines, 1);
    expect(text.softWrap, isFalse);
    expect(text.overflow, isNot(TextOverflow.ellipsis));

    final tile = tester.getRect(find.byType(CefrSkillTrackTile).at(2));
    final labelRect = tester.getRect(label);
    expect(labelRect.height, lessThan(22));
    expect(labelRect.width, lessThanOrEqualTo(tile.width + 0.5));
  });

  testWidgets('tracks sit in a row under the language, in screen order',
      (tester) async {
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
    final vocabulary = find.text(l10n.cefrTrackVocabularyTitle);
    final theory = find.text(l10n.cefrTrackTheoryTitle);
    final communication = find.text(l10n.cefrTrackCommunicationTitle);

    expect(languageY, lessThan(tester.getTopLeft(vocabulary).dy));
    expect(
      tester.getTopLeft(vocabulary).dx,
      lessThan(tester.getTopLeft(theory).dx),
    );
    expect(
      tester.getTopLeft(theory).dx,
      lessThan(tester.getTopLeft(communication).dx),
    );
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

    expect(find.byType(CefrSkillTrackTile), findsNWidgets(3));
    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('tapping the CEFR badge lists the next band milestones',
      (tester) async {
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

    expect(find.byIcon(Icons.info_outline_rounded), findsNothing);
    await tester.tap(find.text('A2'));
    await tester.pumpAndSettle();

    expect(find.text(l10n.cefrMilestoneNextHeading('B1')), findsOneWidget);
    expect(find.text(l10n.cefrMilestoneCards('10', '50')), findsOneWidget);
    expect(find.text(l10n.cefrMilestoneLessons('4', '4')), findsOneWidget);
    expect(
        find.text(l10n.cefrMilestoneExercises('12', '1.000')), findsOneWidget);
    expect(find.text(l10n.cefrMilestoneTalks('0', '1.000')), findsOneWidget);
  });

  testWidgets('tapping a skill level lists how that XP was earned',
      (tester) async {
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

    await tester.tap(find.text(l10n.cefrTrackLevel(8)));
    await tester.pumpAndSettle();

    expect(find.text(l10n.cefrXpSourceHeading), findsOneWidget);
    expect(
      find.text(l10n.cefrTrackXpTowardNext('700', '200')),
      findsOneWidget,
    );
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      find.text(l10n.cefrXpSourceLearnWord('12', '240')),
      findsOneWidget,
    );
    expect(
      find.text(l10n.cefrXpSourceWordBin('20', '200')),
      findsOneWidget,
    );
    expect(
      find.text(l10n.cefrXpSourceGraduateWord('8', '240')),
      findsOneWidget,
    );
  });
}
