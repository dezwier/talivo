import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_grouping.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_tile_data.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_tile_drawer.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String title,
  bool read = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'syntax.item_$id',
    articleTitle: title,
    articleDescription: '$title body',
    cefr: 'A1',
    lemmaCount: 0,
    step: id,
    articleRead: read,
  );
}

LearnMicroArticlesTileData _tile(List<GrammarCatalogFeature> features) {
  return LearnMicroArticlesTileData(
    key: 'group:syntax',
    title: 'Syntax',
    subtitle: '3 articles',
    icon: Icons.account_tree_outlined,
    iconBg: const Color(0xFFE8F0FE),
    iconColor: const Color(0xFF1A73E8),
    showCategoryIconOnRows: false,
    features: features,
  );
}

void main() {
  test('locks unread articles after the lowest-step unread one', () {
    final past = _feature(id: 1, title: 'Past', read: true);
    final current = _feature(id: 2, title: 'Current');
    final later = _feature(id: 3, title: 'Later');
    final catalog = [past, current, later];

    expect(
      grammarCatalogFeatureIsUpcomingLocked(past, progressFeatures: catalog),
      isFalse,
    );
    expect(
      grammarCatalogFeatureIsUpcomingLocked(current, progressFeatures: catalog),
      isFalse,
    );
    expect(
      grammarCatalogFeatureIsUpcomingLocked(later, progressFeatures: catalog),
      isTrue,
    );
  });

  test('locks a later-category first unread against the full catalog', () {
    final current = _feature(id: 2, title: 'Current');
    final later = _feature(id: 10, title: 'Later category first');
    final catalog = [
      _feature(id: 1, title: 'Past', read: true),
      current,
      later,
    ];

    expect(
      grammarCatalogFeatureIsUpcomingLocked(later, progressFeatures: catalog),
      isTrue,
    );
    expect(
      grammarCatalogFeatureIsUpcomingLocked(
        later,
        progressFeatures: [later],
      ),
      isFalse,
    );
  });

  test('unlocks everything when the catalog is fully read', () {
    final catalog = [
      _feature(id: 1, title: 'Done one', read: true),
      _feature(id: 2, title: 'Done two', read: true),
    ];

    expect(
      grammarCatalogFeatureIsUpcomingLocked(
        catalog.last,
        progressFeatures: catalog,
      ),
      isFalse,
    );
  });

  testWidgets(
      'guide drawer greys only later articles; past and current stay open',
      (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LearnMicroArticlesTileDrawer(
            tile: _tile([
              _feature(id: 1, title: 'Past article', read: true),
              _feature(id: 2, title: 'Current article'),
              _feature(id: 3, title: 'Later article'),
            ]),
            isOnline: true,
            scrollController: null,
            lockUpcoming: true,
            onOpenFeature: (feature) async => opened.add(feature.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.tap(find.textContaining('Past article').first);
    await tester.pumpAndSettle();
    expect(opened, [1]);

    await tester.tap(find.textContaining('Current article').first);
    await tester.pumpAndSettle();
    expect(opened, [1, 2]);

    await tester.tap(find.textContaining('Later article').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(opened, [1, 2]);

    double? _titleOpacity(String title) {
      final titleFinder = find.textContaining(title);
      final opacities = find.ancestor(
        of: titleFinder.first,
        matching: find.byType(Opacity),
      );
      expect(opacities, findsWidgets);
      return tester.widget<Opacity>(opacities.first).opacity;
    }

    expect(_titleOpacity('Past article'), 1);
    expect(_titleOpacity('Current article'), 1);
    expect(_titleOpacity('Later article'), 0.45);
  });

  testWidgets(
      'guide drawer locks later-category articles using catalog progress',
      (tester) async {
    final opened = <int>[];
    final later = _feature(id: 10, title: 'Later category first');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LearnMicroArticlesTileDrawer(
            tile: _tile([later]),
            isOnline: true,
            scrollController: null,
            lockUpcoming: true,
            progressFeatures: [
              _feature(id: 1, title: 'Past', read: true),
              _feature(id: 2, title: 'Current'),
              later,
            ],
            onOpenFeature: (feature) async => opened.add(feature.id),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

    await tester.tap(find.textContaining('Later category first').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(opened, isEmpty);
  });
}
