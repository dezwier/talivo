import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/auth/greeting_cards_hero.dart';
import '../../../support/pump_app.dart';

void main() {
  testWidgets('three cards say hello and turn over to other greetings', (tester) async {
    await tester.pumpWidget(localizedApp(const GreetingCardsHero()));
    await tester.pumpAndSettle();
    expect(find.text('Ciao'), findsOneWidget);
    expect(find.text('Hola'), findsOneWidget);
    expect(find.text('Bonjour'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1900));
    await tester.pumpAndSettle();
    expect(find.text('Ciao'), findsNothing);
    expect(find.text('Bonjour'), findsOneWidget);
  });

  testWidgets('the cards stand still when the device asks for less motion', (tester) async {
    await tester.pumpWidget(localizedApp(
      const MediaQuery(data: MediaQueryData(disableAnimations: true), child: GreetingCardsHero()),
    ));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Ciao'), findsOneWidget);
  });

  testWidgets('the cards make room for the keyboard', (tester) async {
    await tester.pumpWidget(localizedApp(
      const MediaQuery(
        data: MediaQueryData(viewInsets: EdgeInsets.only(bottom: 300)),
        child: GreetingCardsHero(),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Ciao'), findsNothing);
  });
}
