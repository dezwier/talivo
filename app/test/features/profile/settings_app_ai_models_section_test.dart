import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/domain/ai_models.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/settings_app_ai_models_section.dart';
import '../../support/pump_app.dart';

const _text = ValueKey<String>('settings-ai-text-model');
const _image = ValueKey<String>('settings-ai-image-model');

AiModels _models({String text = 'newest', List<String>? imageOptions}) =>
    AiModels(
      text: AiModelChoice(
          selected: text, options: const ['gpt-6.1-terra', 'gpt-5-mini']),
      image: AiModelChoice(
          selected: 'newest', options: imageOptions ?? const ['gpt-image-2.5-flare']),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a kind with one model has no picker', (tester) async {
    await pumpLocalizedApp(
      tester,
      SettingsAppAiModelsSection(load: () async => _models()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Card model'), findsOneWidget);
    expect(find.byKey(_text), findsOneWidget);
    expect(find.byKey(_image), findsNothing);
  });

  testWidgets('newest reads as the newest model, with no second entry for it',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      SettingsAppAiModelsSection(load: () async => _models()),
    );
    await tester.pumpAndSettle();
    expect(find.text('gpt-6.1-terra'), findsOneWidget);
    expect(find.textContaining('(newest)'), findsOneWidget);

    await tester.tap(find.byKey(_text));
    await tester.pumpAndSettle();
    // The face and the one menu entry; no separate pinned "gpt-6.1-terra".
    expect(find.text('gpt-6.1-terra'), findsNWidgets(2));
    expect(find.text('gpt-5-mini'), findsOneWidget);
  });

  testWidgets('pins a card model, and back to newest', (tester) async {
    final saved = <String?>[];
    await pumpLocalizedApp(
      tester,
      SettingsAppAiModelsSection(
        load: () async => _models(),
        save: ({textModel, imageModel, userId}) async {
          saved.add(textModel);
          expect(imageModel, isNull);
          return _models(text: textModel!);
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(_text));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-5-mini').last);
    await tester.pumpAndSettle();
    expect(saved, ['gpt-5-mini']);
    expect(find.text('gpt-5-mini'), findsOneWidget);
    expect(find.textContaining('(newest)'), findsNothing);

    await tester.tap(find.byKey(_text));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-6.1-terra').last);
    await tester.pumpAndSettle();
    expect(saved, ['gpt-5-mini', 'newest']);
    expect(find.textContaining('(newest)'), findsOneWidget);
  });

  testWidgets('a pin on the newest model shows as the newest entry',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      SettingsAppAiModelsSection(
          load: () async => _models(text: 'gpt-6.1-terra')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('(newest)'), findsOneWidget);
  });
}
