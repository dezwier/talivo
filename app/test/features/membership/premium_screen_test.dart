import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/membership/data/pack_preview_service.dart';
import 'package:archipelago/src/features/membership/domain/premium_focus.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/membership_paywall_cta.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_sections.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/pump_app.dart';

void main() {
  late AuthProvider auth;
  final asked = <String?>[];
  final fetch = PackPreviewService.fetch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    asked.clear();
    auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 7,
        username: 'tester',
        email: 'tester@example.com',
        langNative: 'en',
        langLearning: 'it',
        createdAt: '2026-01-01T00:00:00Z',
      ));
    PackPreviewService.fetch = (native, learning, pack) async {
      asked.add(pack);
      return {
        'pack': pack ?? 'A1.2',
        'cards': [
          for (final (term, translation) in [('Mare', 'Sea'), ('Casa', 'House'), ('Limone', 'Lemon')])
            {'term': term, 'translation': translation, 'image_url': 'https://example.com/$term.webp'},
        ],
      };
    };
  });
  tearDown(() => PackPreviewService.fetch = fetch);

  Future<void> pump(
    WidgetTester tester, {
    PremiumFocus? focus,
    bool showCta = true,
    Size size = const Size(390, 844),
    double? textScale,
    Locale? locale,
  }) async {
    await pumpLocalizedApp(
      tester,
      PremiumComparisonDrawer(focus: focus, showCta: showCta),
      providers: [ChangeNotifierProvider<AuthProvider>.value(value: auth)],
      size: size,
      textScale: textScale,
      locale: locale,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the next cards on top, the button in view without scrolling', (tester) async {
    await pump(tester);
    expect(asked, [null]);
    for (final word in ['Mare', 'Casa', 'Limone']) {
      expect(find.text(word), findsOneWidget);
    }
    expect(find.text('Your next words are waiting in A1.2'), findsOneWidget);
    expect(find.text('Get Premium').hitTestable(), findsOneWidget);
    expect(find.byType(PremiumTrialTimeline), findsNothing, reason: 'the store gives no trial');
  });

  test('a picture served by the API itself (staging) gets its address, the CDN keeps its own', () async {
    PackPreviewService.fetch = (_, __, ___) async => {
          'pack': 'A1.2',
          'cards': [
            for (final url in ['/assets/5.webp?v=1', 'https://media.example.com/assets/5.webp'])
              {'term': 'Mare', 'translation': 'Sea', 'image_url': url},
          ],
        };
    final preview = await PackPreviewService.load(native: 'en', learning: 'it');
    expect([for (final card in preview!.cards) card.imageUrl], [
      '${ApiConfig.baseUrl}/assets/5.webp?v=1',
      'https://media.example.com/assets/5.webp',
    ]);
  });

  testWidgets('from a locked pack: that pack', (tester) async {
    await pump(tester, focus: const PremiumFocus.pack('B1.3'));
    expect(asked, ['B1.3']);
    expect(findRichText('Unlock B1.3'), findsOneWidget);
  });

  testWidgets('after a finished level: the next level on the medal, no cards asked', (tester) async {
    await pump(tester, focus: const PremiumFocus.level('A2', finished: 'A1'));
    expect(asked, isEmpty);
    expect(findRichText('A1 finished!\nOn to A2'), findsOneWidget);
    expect(find.text('A2'), findsNWidgets(2), reason: 'the medal and the path');
  });

  testWidgets('no cards from the API: the screen still stands', (tester) async {
    PackPreviewService.fetch = (_, __, ___) async => throw Exception('offline');
    await pump(tester);
    expect(findRichText('Talivo Premium'), findsOneWidget);
    expect(find.text('Get Premium').hitTestable(), findsOneWidget);
  });

  testWidgets('with Premium nothing is for sale', (tester) async {
    await pump(tester, showCta: false);
    expect(find.byType(PremiumPaywallCta), findsNothing);
    expect(find.byType(PremiumPaywallLegal), findsNothing);
    expect(find.textContaining('waiting'), findsNothing);
  });

  testWidgets('a row of the comparison explains itself on a tap', (tester) async {
    await pump(tester);
    await tester.ensureVisible(find.text('Theory course'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theory course'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits small phones and large text in every language', (tester) async {
    for (final code in ['en', 'nl', 'de', 'es', 'fr', 'it', 'lt', 'pt']) {
      for (final (size, scale) in [(const Size(320, 568), 1.0), (const Size(360, 740), 1.3), (const Size(390, 844), 2.0)]) {
        await pump(tester, size: size, textScale: scale, locale: Locale(code));
        expect(tester.takeException(), isNull, reason: '$code $size $scale');
      }
    }
  });

  testWidgets('the trial, day by day', (tester) async {
    await pumpLocalizedApp(tester, const PremiumTrialTimeline(days: 7), size: const Size(360, 400));
    for (final text in ['Today', 'Until day 6', 'Cancel for free', 'Day 7', 'First payment']) {
      expect(find.text(text), findsOneWidget);
    }
  });
}
