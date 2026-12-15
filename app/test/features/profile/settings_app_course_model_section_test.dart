import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_course_model_section.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

const _button = ValueKey<String>('settings-course-latest');

GrammarCatalogList _catalog({required bool updateAvailable}) {
  return GrammarCatalogList(
    catalogModel: 'gemini-2.5-pro',
    latestCatalogModel:
        updateAvailable ? 'gemini-3.1-pro-preview' : 'gemini-2.5-pro',
    catalogModels: const ['gemini-3.1-pro-preview', 'gemini-2.5-pro'],
    updateAvailable: updateAvailable,
    features: const [],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<void> pumpSection(
    WidgetTester tester, {
    required SettingsCourseModelsLoader loadCatalog,
    Future<void> Function()? onboard,
  }) async {
    await pumpLocalizedApp(
      tester,
      SettingsAppCourseModelSection(
        nativeLanguageCode: 'en',
        learningLanguageCode: 'lt',
        loadCatalog: loadCatalog,
        onboard: onboard,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('hidden for a user already on the newest model', (tester) async {
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          _catalog(updateAvailable: false),
    );

    expect(find.byKey(_button), findsNothing);
    expect(find.text(l10n.settingsCourseModelLabel), findsNothing);
  });

  testWidgets('hidden when the catalog fails to load', (tester) async {
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          throw Exception('offline'),
    );

    expect(find.byKey(_button), findsNothing);
  });

  testWidgets('offers "latest" without the model name; cancel keeps it',
      (tester) async {
    var onboards = 0;
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          _catalog(updateAvailable: true),
      onboard: () async => onboards += 1,
    );

    expect(find.text(l10n.settingsCourseModelLabel), findsOneWidget);
    expect(find.byKey(_button), findsOneWidget);
    expect(find.textContaining('gemini'), findsNothing);

    await tester.tap(find.byKey(_button));
    await tester.pumpAndSettle();
    expect(find.text(l10n.courseLatestModelTitle), findsOneWidget);
    expect(find.textContaining('gemini'), findsNothing);

    await tester.tap(find.text(l10n.courseLatestModelNotNow));
    await tester.pumpAndSettle();
    expect(onboards, 0);
    expect(find.byKey(_button), findsOneWidget);
  });

  testWidgets('confirming onboards latest and hides the option',
      (tester) async {
    var onboards = 0;
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          _catalog(updateAvailable: onboards == 0),
      onboard: () async => onboards += 1,
    );

    await tester.tap(find.byKey(_button));
    await tester.pumpAndSettle();
    await tester
        .tap(find.widgetWithText(FilledButton, l10n.courseLatestModelOnboard));
    await tester.pumpAndSettle();

    expect(onboards, 1);
    expect(find.byKey(_button), findsNothing);
  });

  testWidgets('a failed onboard keeps the option', (tester) async {
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          _catalog(updateAvailable: true),
      onboard: () async => throw Exception('500'),
    );

    await tester.tap(find.byKey(_button));
    await tester.pumpAndSettle();
    await tester
        .tap(find.widgetWithText(FilledButton, l10n.courseLatestModelOnboard));
    await tester.pumpAndSettle();

    expect(find.byKey(_button), findsOneWidget);
  });
}
