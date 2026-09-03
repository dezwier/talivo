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

  testWidgets('shows the attained level and the count toward the next one',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress(
            kind: CefrTrackKind.vocabulary,
            value: 1200,
            level: 'A2',
            nextLevel: 'B1',
            nextThreshold: 2000,
          ),
        ),
      ),
    );

    expect(find.text('A2'), findsOneWidget);
    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(
      find.text(
        l10n.cefrTrackTowardNext(
          '1.200',
          '2.000',
          l10n.cefrTrackVocabularyUnit,
          'B1',
        ),
      ),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.6, 0.0001));
  });

  testWidgets('below A1 the badge is muted and the next target is A1',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress(
            kind: CefrTrackKind.theory,
            value: 0,
            nextLevel: 'A1',
            nextThreshold: 1000,
          ),
        ),
      ),
    );

    expect(find.text(kCefrNoLevelLabel), findsOneWidget);
    expect(
      find.text(
        l10n.cefrTrackTowardNext(
          '0',
          '1.000',
          l10n.cefrTrackTheoryUnit,
          'A1',
        ),
      ),
      findsOneWidget,
    );
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0);
  });

  testWidgets('at the top level the bar is full and no target is shown',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            value: 6000,
            level: 'C2',
          ),
        ),
      ),
    );

    expect(find.text('C2'), findsOneWidget);
    expect(
      find.text(
        l10n.cefrTrackComplete('6.000', l10n.cefrTrackCommunicationUnit),
      ),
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
        _wrap(CefrProgressTrackCard(track: CefrTrackProgress.empty(kind))),
      );
      expect(find.byIcon(cefrTrackIcon(kind)), findsOneWidget);
    }

    expect(cefrTrackIcon(CefrTrackKind.vocabulary), Icons.view_carousel_rounded);
    expect(cefrTrackIcon(CefrTrackKind.theory), Icons.route_rounded);
    expect(cefrTrackIcon(CefrTrackKind.communication), Icons.forum_outlined);
  });

  testWidgets('while loading the chrome shows without a count', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
          isLoading: true,
        ),
      ),
    );

    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(find.textContaining('/'), findsNothing);
  });
}
