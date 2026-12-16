import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_course_model_section.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

const _picker = ValueKey<String>('settings-course-model');
const _newest = 'gemini-3.1-pro-preview';
const _older = 'gemini-2.5-pro';

GrammarCatalogList _catalog({
  String current = _older,
  List<String> models = const [_newest, _older],
}) {
  return GrammarCatalogList(
    catalogModel: current,
    latestCatalogModel: models.first,
    catalogModels: models,
    updateAvailable: current != models.first,
    features: const [],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final l10n = lookupAppLocalizations(const Locale('en'));

  Future<void> pumpSection(
    WidgetTester tester, {
    required SettingsCourseModelsLoader loadCatalog,
    SettingsCourseModelSwitcher? switchModel,
  }) async {
    await pumpLocalizedApp(
      tester,
      SettingsAppCourseModelSection(
        nativeLanguageCode: 'en',
        learningLanguageCode: 'lt',
        loadCatalog: loadCatalog,
        switchModel: switchModel,
      ),
    );
    await tester.pumpAndSettle();
  }

  SettingsCourseModelsLoader loader(GrammarCatalogList Function() catalog) =>
      ({required learningLanguageCode, required nativeLanguageCode}) async =>
          catalog();

  testWidgets('hidden with a single course model', (tester) async {
    await pumpSection(
      tester,
      loadCatalog: loader(() => _catalog(current: _older, models: [_older])),
    );
    expect(find.byKey(_picker), findsNothing);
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
    expect(find.byKey(_picker), findsNothing);
  });

  testWidgets('shows the current model; the newest is marked in the menu',
      (tester) async {
    await pumpSection(tester, loadCatalog: loader(_catalog));
    expect(find.text(l10n.settingsCourseModelLabel), findsOneWidget);
    expect(find.text(_older), findsOneWidget);
    expect(find.textContaining('(newest)'), findsNothing);

    await tester.tap(find.byKey(_picker));
    await tester.pumpAndSettle();
    expect(find.text(_newest), findsOneWidget);
    expect(find.textContaining('(newest)'), findsOneWidget);
  });

  testWidgets('switching asks first; cancel keeps the model', (tester) async {
    final switched = <String>[];
    await pumpSection(
      tester,
      loadCatalog: loader(_catalog),
      switchModel: (m) async => switched.add(m),
    );
    await tester.tap(find.byKey(_picker));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_newest));
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsCourseModelSwitchTitle), findsOneWidget);

    await tester.tap(find.text(l10n.commonCancelButton));
    await tester.pumpAndSettle();
    expect(switched, isEmpty);
  });

  testWidgets('confirming switches to the chosen model', (tester) async {
    var current = _older;
    await pumpSection(
      tester,
      loadCatalog: loader(() => _catalog(current: current)),
      switchModel: (m) async => current = m,
    );
    await tester.tap(find.byKey(_picker));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_newest));
    await tester.pumpAndSettle();
    await tester.tap(
        find.widgetWithText(FilledButton, l10n.settingsCourseModelSwitch));
    await tester.pumpAndSettle();

    expect(current, _newest);
    expect(find.textContaining('(newest)'), findsOneWidget);
  });

  testWidgets('a failed switch keeps the model', (tester) async {
    await pumpSection(
      tester,
      loadCatalog: loader(_catalog),
      switchModel: (m) async => throw Exception('500'),
    );
    await tester.tap(find.byKey(_picker));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_newest));
    await tester.pumpAndSettle();
    await tester.tap(
        find.widgetWithText(FilledButton, l10n.settingsCourseModelSwitch));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsCourseModelSwitchFailed), findsOneWidget);
    expect(find.textContaining('(newest)'), findsNothing);
  });
}
