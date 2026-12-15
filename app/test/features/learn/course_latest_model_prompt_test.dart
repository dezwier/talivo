import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import 'package:archipelago/src/features/learn/data/latest_course_model_store.dart';
import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:archipelago/src/features/learn/domain/latest_course_model.dart';
import 'package:archipelago/src/features/learn/presentation/widgets/course/course_latest_model_prompt.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

GrammarCatalogList _catalog({
  bool updateAvailable = true,
  String latest = 'model-b',
}) {
  return GrammarCatalogList(
    catalogModel: 'model-a',
    latestCatalogModel: latest,
    catalogModels: [latest, 'model-a'],
    updateAvailable: updateAvailable,
    features: const [],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupAppLocalizations(const Locale('en'));
  const store = LatestCourseModelStore();

  group('shouldOfferLatestCourseModel', () {
    test('not for a user on the newest model', () {
      expect(
        shouldOfferLatestCourseModel(_catalog(updateAvailable: false)),
        isFalse,
      );
    });

    test('for a user behind the newest model', () {
      expect(shouldOfferLatestCourseModel(_catalog()), isTrue);
    });

    test('not again for a newest model the user declined', () {
      expect(
        shouldOfferLatestCourseModel(_catalog(), declinedLatest: 'model-b'),
        isFalse,
      );
    });

    test('again once a newer model than the declined one is built', () {
      expect(
        shouldOfferLatestCourseModel(
          _catalog(latest: 'model-c'),
          declinedLatest: 'model-b',
        ),
        isTrue,
      );
    });
  });

  group('maybeOfferLatestCourseModel', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> offer(
      WidgetTester tester,
      GrammarCatalogList catalog, {
      required Future<void> Function() onboard,
      int? userId = 7,
    }) async {
      await pumpLocalizedApp(
        tester,
        AppSnackbarHost(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => maybeOfferLatestCourseModel(
                context,
                catalog: catalog,
                userId: userId,
                learningLanguageCode: 'lt',
                nativeLanguageCode: 'en',
                onboard: onboard,
              ),
              child: const Text('load'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('load'));
      await tester.pumpAndSettle();
    }

    testWidgets('no prompt for a user on the newest model', (tester) async {
      await offer(
        tester,
        _catalog(updateAvailable: false),
        onboard: () async {},
      );
      expect(find.text(l10n.courseLatestModelTitle), findsNothing);
    });

    testWidgets('accepting onboards latest; the model name stays hidden',
        (tester) async {
      var onboards = 0;
      await offer(tester, _catalog(), onboard: () async => onboards += 1);

      expect(find.text(l10n.courseLatestModelTitle), findsOneWidget);
      expect(find.textContaining('model-'), findsNothing);
      await tester.tap(find.text(l10n.courseLatestModelOnboard));
      await tester.pumpAndSettle();

      expect(onboards, 1);
      expect(find.text(l10n.courseLatestModelDone), findsOneWidget);
    });

    testWidgets('declining points to Settings and does not ask again',
        (tester) async {
      var onboards = 0;
      await offer(tester, _catalog(), onboard: () async => onboards += 1);

      await tester.tap(find.text(l10n.courseLatestModelNotNow));
      await tester.pumpAndSettle();
      expect(onboards, 0);
      expect(find.text(l10n.courseLatestModelLater), findsOneWidget);
      expect(
        await store.declined(
          userId: 7,
          learningLanguageCode: 'lt',
          nativeLanguageCode: 'en',
        ),
        'model-b',
      );

      await tester.tap(find.text('load'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.courseLatestModelTitle), findsNothing);
    });

    testWidgets('asks again when a newer model is built', (tester) async {
      SharedPreferences.setMockInitialValues({
        'course_latest_declined:7_lt::en': 'model-b',
      });
      await offer(
        tester,
        _catalog(latest: 'model-c'),
        onboard: () async {},
      );
      expect(find.text(l10n.courseLatestModelTitle), findsOneWidget);
    });

    testWidgets('no prompt when signed out', (tester) async {
      await offer(tester, _catalog(), onboard: () async {}, userId: null);
      expect(find.text(l10n.courseLatestModelTitle), findsNothing);
    });
  });
}
