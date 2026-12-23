import 'package:archipelago/src/features/membership/presentation/widgets/membership_comparison_drawer.dart';
import 'package:archipelago/src/features/membership/presentation/widgets/premium_profile_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_header_card.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_app.dart';

void main() {
  testWidgets('the card opens Premium; without a store it says nothing about a trial', (tester) async {
    await pumpLocalizedApp(tester, const PremiumProfileCard(), size: const Size(420, 900));
    await tester.pumpAndSettle();
    expect(find.text('All packs and theory up to C2'), findsOneWidget);
    expect(find.textContaining('days free'), findsNothing);
    await tester.tap(find.byKey(const ValueKey(PremiumProfileCard.cardKey)));
    await tester.pumpAndSettle();
    expect(find.byType(PremiumComparisonDrawer), findsOneWidget);
  });

  testWidgets('the header shows the Premium badge only when asked', (tester) async {
    for (final badge in [false, true]) {
      await pumpLocalizedApp(
        tester,
        ProfileHeaderCard(
          currentUser: User(
            id: 7,
            username: 'tester',
            email: 'tester@example.com',
            langNative: 'en',
            createdAt: '2026-01-01T00:00:00Z',
          ),
          isRefreshingStats: false,
          showPremiumBadge: badge,
        ),
        size: const Size(420, 900),
      );
      expect(find.byTooltip('Premium'), badge ? findsOneWidget : findsNothing);
    }
  });
}
