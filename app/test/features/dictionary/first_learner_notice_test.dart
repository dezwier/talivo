import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/dictionary/domain/first_learner_status.dart';
import 'package:archipelago/src/features/dictionary/presentation/helpers/first_learner_notice.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

class _FakeAuth extends ChangeNotifier implements AuthProvider {
  @override
  final User? currentUser = User(
    id: 7,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'eu',
    langLearning: 'sa',
    createdAt: '2026-01-01T00:00:00Z',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The toast goes in once the API answered, after the frame that asked.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

void main() {
  late int calls;

  setUp(() {
    FirstLearnerNotice.reset();
    calls = 0;
  });
  tearDown(FirstLearnerNotice.reset);

  void answer(FirstLearnerStatus status) {
    FirstLearnerNotice.fetch = () async {
      calls++;
      return status;
    };
  }

  Future<BuildContext> pump(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: _FakeAuth(),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(builder: (c) {
            context = c;
            return const SizedBox.expand();
          }),
        ),
      ),
    );
    return context;
  }

  testWidgets('the first with a language hears its translations come overnight',
      (tester) async {
    answer(const FirstLearnerStatus(languages: {'sa'}));
    final context = await pump(tester);

    FirstLearnerNotice.missingTranslation(context, 'sa');
    FirstLearnerNotice.missingTranslation(context, 'SA');
    await settle(tester);

    expect(find.textContaining('among the first to learn SA'), findsOneWidget);
    expect(find.textContaining('overnight'), findsOneWidget);
    expect(calls, 1);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('picking a language says so too, once with the card gap',
      (tester) async {
    answer(const FirstLearnerStatus(languages: {'sa'}));
    final context = await pump(tester);

    FirstLearnerNotice.languageChosen(context, 'sa');
    await settle(tester);
    expect(find.textContaining('overnight'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    FirstLearnerNotice.missingTranslation(context, 'sa');
    await settle(tester);
    expect(find.textContaining('overnight'), findsNothing);
    expect(calls, 1);
  });

  testWidgets('no toast when someone else has the language', (tester) async {
    answer(const FirstLearnerStatus(languages: {'eu'}));
    final context = await pump(tester);

    FirstLearnerNotice.missingTranslation(context, 'sa');
    FirstLearnerNotice.missingTranslation(context, 'en');
    await settle(tester);

    expect(find.textContaining('overnight'), findsNothing);
    expect(calls, 1);
  });

  testWidgets('a failed request shows nothing and asks again later',
      (tester) async {
    FirstLearnerNotice.fetch = () async {
      calls++;
      throw Exception('offline');
    };
    final context = await pump(tester);

    FirstLearnerNotice.missingTranslation(context, 'sa');
    await settle(tester);
    FirstLearnerNotice.missingTranslation(context, 'eu');
    await settle(tester);

    expect(find.textContaining('overnight'), findsNothing);
    expect(calls, 2);
  });
}
