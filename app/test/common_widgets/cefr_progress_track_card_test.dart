import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
import 'package:archipelago/src/constants/app_colors.dart';
import 'package:archipelago/src/constants/cefr_colors.dart';
import 'package:archipelago/src/features/shared/domain/cefr_progress.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  );
}

const _vocabularyTrack = CefrTrackProgress(
  kind: CefrTrackKind.vocabulary,
  xp: 1200,
  level: 10,
  xpIntoLevel: 40,
  xpToNext: 160,
  sources: [
    CefrXpSource(kind: 'learn_word_card', count: 20, xp: 400),
    CefrXpSource(kind: 'graduate_word', count: 10, xp: 300),
  ],
);

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('the skill tile is the name and level, without a progress bar',
      (tester) async {
    await tester
        .pumpWidget(_wrap(const CefrSkillTrackTile(track: _vocabularyTrack)));

    expect(find.text(l10n.cefrTrackLevel(10)), findsOneWidget);
    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(
        find.byIcon(cefrTrackIcon(CefrTrackKind.vocabulary)), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(
      find.text(l10n.cefrTrackXpTowardNext('1.200', '160')),
      findsNothing,
    );
  });

  testWidgets('tapping the badge shows progress, XP, and how it was earned',
      (tester) async {
    await tester.pumpWidget(
      _wrap(const CefrSkillLevelBadge(track: _vocabularyTrack)),
    );

    expect(find.byType(LinearProgressIndicator), findsNothing);
    await tester.tap(find.text(l10n.cefrTrackLevel(10)));
    await tester.pumpAndSettle();

    expect(find.text(l10n.cefrTrackLevel(10)), findsNWidgets(2));
    expect(
      find.text(l10n.cefrTrackXpTowardNext('1.200', '160')),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.2, 0.0001));
    expect(find.text(l10n.cefrXpSourceHeading), findsOneWidget);
    expect(
      find.text(l10n.cefrXpSourceLearnWord('20', '400')),
      findsOneWidget,
    );
    expect(
      find.text(l10n.cefrXpSourceGraduateWord('10', '300')),
      findsOneWidget,
    );
  });

  testWidgets('the XP overlay stays dark in dark theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        theme: ThemeData(
          colorScheme: AppColors.lightColorScheme,
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: AppColors.darkColorScheme,
          useMaterial3: true,
        ),
        themeMode: ThemeMode.dark,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: CefrSkillLevelBadge(track: _vocabularyTrack),
        ),
      ),
    );

    await tester.tap(find.text(l10n.cefrTrackLevel(10)));
    await tester.pumpAndSettle();

    final material = tester.widget<Material>(
      find
          .ancestor(
            of: find.byType(LinearProgressIndicator),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.color, AppColors.lightInverseSurface);
    expect(
      Theme.of(tester.element(find.byType(LinearProgressIndicator)))
          .colorScheme
          .onInverseSurface,
      AppColors.lightOnInverseSurface,
    );
  });

  testWidgets(
      'at the top level the expanded bar is full and remaining XP is omitted',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrSkillLevelBadge(
          track: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            xp: 13034431,
            level: 99,
          ),
        ),
      ),
    );

    await tester.tap(find.text(l10n.cefrTrackLevel(99)));
    await tester.pumpAndSettle();

    expect(find.text(l10n.cefrTrackXpComplete('13.034.431')), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 1);
  });

  testWidgets('each track tile carries the icon of the screen it is earned on',
      (tester) async {
    for (final kind in CefrTrackKind.values) {
      await tester.pumpWidget(
        _wrap(CefrSkillTrackTile(track: CefrTrackProgress.empty(kind))),
      );
      expect(find.byIcon(cefrTrackIcon(kind)), findsOneWidget);
    }

    expect(
        cefrTrackIcon(CefrTrackKind.vocabulary), Icons.view_carousel_rounded);
    expect(cefrTrackIcon(CefrTrackKind.theory), Icons.route_rounded);
    expect(cefrTrackIcon(CefrTrackKind.communication), Icons.forum_outlined);
  });

  testWidgets('the skill badge keeps the track name for screen readers',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        const CefrSkillLevelBadge(
          track: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            xp: 3400,
            level: 20,
            xpIntoLevel: 10,
            xpToNext: 90,
          ),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel(
        RegExp(
          '${RegExp.escape(l10n.cefrTrackCommunicationTitle)}.*'
          '${RegExp.escape(l10n.cefrTrackLevel(20))}',
        ),
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('a mid-teens skill level uses the darker green CEFR band',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrSkillLevelBadge(
          track: CefrTrackProgress(
            kind: CefrTrackKind.vocabulary,
            level: 15,
          ),
        ),
      ),
    );

    final scheme =
        Theme.of(tester.element(find.byType(CefrSkillLevelBadge))).colorScheme;
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(CefrSkillLevelBadge),
            matching: find.byType(Container),
          )
          .first,
    );
    expect(
      (container.decoration as BoxDecoration).color,
      cefrPastelBg('A2', scheme),
    );
  });
}
