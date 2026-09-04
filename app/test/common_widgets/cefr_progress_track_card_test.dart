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

/// Taps the level badge and lets the tooltip fade in.
Future<void> _tapBadge(WidgetTester tester, String level) async {
  await tester.tap(find.text(level));
  await tester.pump(const Duration(milliseconds: 250));
}

/// Lets the tooltip time out so no timer outlives the tree.
Future<void> _dismissTooltip(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 4));
  await tester.pumpAndSettle();
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('shows the attained level, and the count when the badge is '
      'tapped', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackContent(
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
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.6, 0.0001));

    final count = l10n.cefrTrackTowardNext(
      '1.200',
      '2.000',
      l10n.cefrTrackVocabularyUnit,
      'B1',
    );
    expect(find.text(count), findsNothing);

    await _tapBadge(tester, 'A2');
    expect(find.text(count), findsOneWidget);
    await _dismissTooltip(tester);
  });

  testWidgets('below A1 the badge reads Pre-A1 and the next target is A1',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackContent(
          track: CefrTrackProgress(
            kind: CefrTrackKind.theory,
            value: 0,
            nextLevel: 'A1',
            nextThreshold: 1000,
          ),
        ),
      ),
    );

    expect(find.text('Pre-A1'), findsOneWidget);
    expect(kCefrNoLevelLabel, 'Pre-A1');
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0);

    await _tapBadge(tester, 'Pre-A1');
    expect(
      find.text(
        l10n.cefrTrackTowardNext('0', '1.000', l10n.cefrTrackTheoryUnit, 'A1'),
      ),
      findsOneWidget,
    );
    await _dismissTooltip(tester);
  });

  testWidgets('at the top level the bar is full and no target is shown',
      (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackContent(
          track: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            value: 6000,
            level: 'C2',
          ),
        ),
      ),
    );

    expect(find.text('C2'), findsOneWidget);
    await _tapBadge(tester, 'C2');
    expect(
      find.text(
        l10n.cefrTrackComplete('6.000', l10n.cefrTrackCommunicationUnit),
      ),
      findsOneWidget,
    );
    await _dismissTooltip(tester);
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

  testWidgets('while loading the chrome shows without a count', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackContent(
          track: CefrTrackProgress.empty(CefrTrackKind.vocabulary),
          isLoading: true,
        ),
      ),
    );

    expect(find.text(l10n.cefrTrackVocabularyTitle), findsOneWidget);
    expect(find.textContaining('/'), findsNothing);
  });

  testWidgets('the hub card is only the bar and the level', (tester) async {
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
          compact: true,
        ),
      ),
    );

    expect(find.text('A2'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, closeTo(0.6, 0.0001));

    // The screen already says which track this is.
    expect(find.text(l10n.cefrTrackVocabularyTitle), findsNothing);
    expect(find.textContaining(l10n.cefrTrackVocabularyUnit), findsNothing);
    expect(find.byIcon(cefrTrackIcon(CefrTrackKind.vocabulary)), findsNothing);

    // The count is a tap on the badge away, here too.
    await _tapBadge(tester, 'A2');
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
    await _dismissTooltip(tester);
  });

  testWidgets('the tooltip stays inside the viewport at either edge',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _wrap(
        const Align(
          alignment: Alignment.topRight,
          child: SizedBox(
            width: 200,
            child: CefrProgressTrackCard(
              track: CefrTrackProgress(
                kind: CefrTrackKind.communication,
                value: 3400,
                level: 'B1',
                nextLevel: 'B2',
                nextThreshold: 4000,
              ),
            ),
          ),
        ),
      ),
    );

    await _tapBadge(tester, 'B1');
    final count = l10n.cefrTrackTowardNext(
      '3.400',
      '4.000',
      l10n.cefrTrackCommunicationUnit,
      'B2',
    );
    final tooltip = tester.getRect(find.text(count));
    expect(tooltip.left, greaterThanOrEqualTo(0));
    expect(tooltip.right, lessThanOrEqualTo(360));
    expect(tooltip.top, greaterThanOrEqualTo(0));
    expect(tooltip.bottom, lessThanOrEqualTo(640));
    await _dismissTooltip(tester);
  });

  testWidgets('the hub card keeps the track name for screen readers',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        const CefrProgressTrackCard(
          track: CefrTrackProgress(
            kind: CefrTrackKind.communication,
            value: 3400,
            level: 'B1',
            nextLevel: 'B2',
            nextThreshold: 4000,
          ),
        ),
      ),
    );

    expect(
      find.bySemanticsLabel('${l10n.cefrTrackCommunicationTitle}: B1'),
      findsOneWidget,
    );
    handle.dispose();
  });
}
