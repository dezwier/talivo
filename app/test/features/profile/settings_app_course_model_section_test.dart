import 'package:archipelago/src/features/learn/domain/grammar_catalog_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_course_model_section.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpSection(
    WidgetTester tester, {
    required SettingsCourseModelsLoader loadCatalog,
    SettingsCourseModelSelector? selectModel,
    String? native = 'en',
    String? learning = 'lt',
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SettingsAppCourseModelSection(
            nativeLanguageCode: native,
            learningLanguageCode: learning,
            loadCatalog: loadCatalog,
            selectModel: selectModel,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('hidden when only one model is available', (tester) async {
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async {
        return GrammarCatalogList(
          catalogModel: 'gemini-2.5-pro',
          catalogModels: const ['gemini-2.5-pro'],
          features: const [],
        );
      },
    );

    expect(find.byKey(const ValueKey<String>('settings-course-model')),
        findsNothing);
  });

  testWidgets('shows and selects a model when multiple are available',
      (tester) async {
    String? selected;
    var loads = 0;
    await pumpSection(
      tester,
      loadCatalog: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async {
        loads += 1;
        return GrammarCatalogList(
          catalogModel: 'gemini-2.5-pro',
          catalogModels: const [
            'gemini-3.1-pro-preview',
            'gemini-2.5-pro',
          ],
          features: const [],
        );
      },
      selectModel: ({String? model}) async {
        selected = model;
      },
    );

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.settingsCourseModelLabel), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('settings-course-model')),
        findsOneWidget);
    expect(loads, 1);

    await tester
        .tap(find.byKey(const ValueKey<String>('settings-course-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gemini-3.1-pro-preview').last);
    await tester.pumpAndSettle();
    expect(selected, 'gemini-3.1-pro-preview');
  });

  testWidgets('reloads when learning language changes', (tester) async {
    final pairs = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: _LanguageSwitchHost(
            onLoad: ({
              required learningLanguageCode,
              required nativeLanguageCode,
            }) async {
              pairs.add('$nativeLanguageCode->$learningLanguageCode');
              return GrammarCatalogList(
                catalogModel: 'gemini-2.5-pro',
                catalogModels: const [
                  'gemini-3.1-pro-preview',
                  'gemini-2.5-pro',
                ],
                features: const [],
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(pairs, ['en->lt']);

    await tester.tap(find.text('switch'));
    await tester.pumpAndSettle();
    expect(pairs, ['en->lt', 'en->de']);
  });
}

class _LanguageSwitchHost extends StatefulWidget {
  const _LanguageSwitchHost({required this.onLoad});

  final SettingsCourseModelsLoader onLoad;

  @override
  State<_LanguageSwitchHost> createState() => _LanguageSwitchHostState();
}

class _LanguageSwitchHostState extends State<_LanguageSwitchHost> {
  String _learning = 'lt';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextButton(
          onPressed: () => setState(() => _learning = 'de'),
          child: const Text('switch'),
        ),
        SettingsAppCourseModelSection(
          nativeLanguageCode: 'en',
          learningLanguageCode: _learning,
          loadCatalog: widget.onLoad,
        ),
      ],
    );
  }
}
