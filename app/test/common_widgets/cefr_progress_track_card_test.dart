import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/cefr_progress_track_card.dart';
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

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('shows the skill level, XP, and remaining XP', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackContent(
          track: CefrTrackProgress(
            kind: CefrTrackKind.vocabulary,
            xp: 1200,
            level: 10,
            xpIntoLevel: 40,
            xpToNext: 160,
          ),
        ),
      ),
    );

    expect(find.text(l10n.cefrTrackLevel(10)), findsOneWidget);
    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(
      find.text(l10n.cefrTrackXpTowardNext('1.200', '160')),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.2, 0.0001));
  });

  testWidgets('at the top level the bar is full and remaining XP is omitted',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackContent(
          track: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            xp: 13034431,
            level: 99,
          ),
        ),
      ),
    );

    expect(find.text(l10n.cefrTrackLevel(99)), findsOneWidget);
    expect(
      find.text(l10n.cefrTrackXpComplete('13.034.431')),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 1);
  });

  testWidgets('each track carries the icon of the screen it is earned on',
      (tester) async {
    for (final kind in CefrTrackKind.values) {
      await tester.pumpWidget(
        _wrap(CefrProgressTrackContent(track: CefrTrackProgress.empty(kind))),
      );
      expect(find.byIcon(cefrTrackIcon(kind)), findsOneWidget);
    }

    expect(cefrTrackIcon(CefrTrackKind.vocabulary), Icons.view_carousel_rounded);
    expect(cefrTrackIcon(CefrTrackKind.theory), Icons.route_rounded);
    expect(cefrTrackIcon(CefrTrackKind.communication), Icons.forum_outlined);
  });

  testWidgets('the hub card is the bar, level, and XP line', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress(
            kind: CefrTrackKind.vocabulary,
            xp: 1200,
            level: 10,
            xpIntoLevel: 40,
            xpToNext: 160,
          ),
          compact: true,
        ),
      ),
    );

    expect(find.text(l10n.cefrTrackLevel(10)), findsOneWidget);
    expect(
      find.text(l10n.cefrTrackXpTowardNext('1.200', '160')),
      findsOneWidget,
    );
    expect(find.text(l10n.cefrTrackVocabularyTitle), findsNothing);
    expect(find.byIcon(cefrTrackIcon(CefrTrackKind.vocabulary)), findsNothing);
  });

  testWidgets('the hub card keeps the track name for screen readers',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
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
        '${l10n.cefrTrackCommunicationTitle}: ${l10n.cefrTrackLevel(20)}',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('tapping the hub level lists how that XP was earned',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress(
            kind: CefrTrackKind.vocabulary,
            xp: 1200,
            level: 10,
            xpIntoLevel: 40,
            xpToNext: 160,
            sources: [
              CefrXpSource(kind: 'learn_word_card', count: 20, xp: 400),
              CefrXpSource(kind: 'graduate_word', count: 10, xp: 300),
            ],
          ),
          compact: true,
        ),
      ),
    );

    await tester.tap(find.text(l10n.cefrTrackLevel(10)));
    await tester.pumpAndSettle();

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
}
