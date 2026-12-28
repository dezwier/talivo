import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/domain/trophy.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophies_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_art.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/trophy_detail_drawer.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/create_harness.dart' show createTestUser;
import '../../support/pump_app.dart';

int _id = 0;

Trophy _trophy(String subject, String category, String period, {String? language = 'jp', String start = '2026-01-05'}) =>
    Trophy(
      id: ++_id,
      category: category,
      subject: subject,
      periodType: period,
      periodStart: start,
      languageCode: language,
      rank: 1,
    );

void main() {
  test('a trophy from an older API is a Words trophy', () {
    final trophy = Trophy.fromJson({
      'id': 1,
      'category': 'learn',
      'period_type': 'week',
      'period_start': '2026-01-05',
      'language_code': 'fr',
      'rank': 2,
    });
    expect(trophy.subject, 'words');
    expect(StudyMode.fromSubject(trophy.subject), StudyMode.vocabulary);
    expect(Trophy.fromJson({...trophy.toJson(), 'subject': 'rules'}).subject, 'rules');
  });

  test('trophies group by language, subject, category and period', () {
    final groups = Trophy.grouped([
      _trophy('words', 'learn', 'week'),
      _trophy('symbols', 'learn', 'week'),
      _trophy('words', 'learn', 'week', start: '2026-01-12'),
      _trophy('words', 'learn', 'week', language: 'fr'),
      _trophy('words', 'graduate', 'week'),
    ]);
    expect(groups.map((g) => g.length), [2, 1, 1, 1]);
  });

  testWidgets('one row of cups: by period, then language, then graduated first, then subject', (tester) async {
    await tester.pumpWidget(localizedApp(
      SingleChildScrollView(
        child: TrophiesContent(
          languageOrder: const ['jp', 'es'],
          trophies: [
            _trophy('rules', 'learn', 'week', language: 'es'),
            _trophy('words', 'learn', 'week'),
            _trophy('rules', 'graduate', 'week'),
            _trophy('symbols', 'learn', 'week'),
            _trophy('symbols', 'learn', 'week', start: '2026-01-12'),
            _trophy('symbols', 'graduate', 'week'),
            _trophy('rules', 'graduate', 'year', language: 'es'),
            _trophy('words', 'write', 'month'), // legacy: never shown
          ],
        ),
      ),
    ));

    final cups = tester.widgetList<TrophyArt>(find.byType(TrophyArt)).toList();
    expect(cups.map((c) => (c.subject, c.category, c.periodType, c.languageCode)), [
      ('rules', 'graduate', 'year', 'es'),
      ('symbols', 'graduate', 'week', 'jp'),
      ('rules', 'graduate', 'week', 'jp'),
      ('symbols', 'learn', 'week', 'jp'),
      ('words', 'learn', 'week', 'jp'),
      ('rules', 'learn', 'week', 'es'),
    ]);
    // One row: every cup stands on the same line.
    expect(cups.map((c) => tester.getBottomLeft(find.byWidget(c)).dy).toSet(), hasLength(1));
    expect(find.text('×2'), findsOneWidget);

    Iterable<String> assets() => tester
        .widgetList<Image>(find.byType(Image))
        .map((image) => (image.image as AssetImage).assetName);
    expect(
      assets(),
      containsAll([
        'assets/images/trophies/learn_week.png',
        'assets/images/trophies/emblem_symbols_learn.png',
        'assets/languages/jp.png',
        'assets/images/trophies/graduate_year.png',
        'assets/images/trophies/emblem_rules_graduate.png',
        'assets/languages/es.png',
      ]),
    );
  });

  testWidgets('a Phrases cup has its own emblem, a place after Words, and a drawer that names Phrases', (tester) async {
    final trophy = _trophy('phrases', 'learn', 'week', language: 'es');
    final opened = <List<Trophy>>[];
    await tester.pumpWidget(localizedApp(
      SingleChildScrollView(
        child: TrophiesContent(
          trophies: [trophy, _trophy('words', 'learn', 'week', language: 'es')],
          trophyOwner: createTestUser,
          onTrophyGroupTap: (context, group, owner) {
            opened.add(group);
            showTrophyDetailDrawer(context, group: group, owner: owner);
          },
        ),
      ),
    ));
    expect(
      tester.getTopLeft(find.byWidgetPredicate((w) => w is TrophyArt && w.subject == 'words')).dx,
      lessThan(tester.getTopLeft(find.byWidgetPredicate((w) => w is TrophyArt && w.subject == 'phrases')).dx),
    );
    for (final category in ['learn', 'graduate']) {
      final asset = TrophyArt.emblemAsset('phrases', category);
      expect((await tester.runAsync(() => rootBundle.load(asset)))!.lengthInBytes, greaterThan(0));
    }
    expect(
      tester.widgetList<Image>(find.byType(Image)).map((image) => (image.image as AssetImage).assetName),
      contains('assets/images/trophies/emblem_phrases_learn.png'),
    );

    await tester.tap(find.byWidgetPredicate((w) => w is TrophyArt && w.subject == 'phrases'));
    await tester.pumpAndSettle();
    expect(opened.single.single.subject, 'phrases');
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text('${l10n.leaderboardLeaderboardLearning} · ${l10n.studyModePhrases}'), findsOneWidget);
  });

  testWidgets('a trophy across all languages shows a globe in the flag window', (tester) async {
    await tester.pumpWidget(localizedApp(TrophyArt.of(_trophy('words', 'learn', 'month', language: null), height: 120)));
    expect(find.byIcon(Icons.public), findsOneWidget);
  });
}
