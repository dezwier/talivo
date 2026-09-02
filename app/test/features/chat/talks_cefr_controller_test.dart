import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:archipelago/src/features/chat/presentation/controllers/talks_cefr_controller.dart';
import 'package:archipelago/src/features/learn/data/grammar_catalog_service.dart';

GrammarCatalogFeature _feature({
  required int id,
  required String cefr,
  int? step,
  bool articleRead = false,
}) {
  return GrammarCatalogFeature(
    id: id,
    name: 'feature.$id',
    articleTitle: 'Feature $id',
    articleDescription: '',
    cefr: cefr,
    lemmaCount: 1,
    step: step,
    articleRead: articleRead,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('course snapshot matches Course current CEFR', () {
    expect(
      talksCourseCefrFrom(features: [
        _feature(id: 1, cefr: 'A1', step: 1),
        _feature(id: 2, cefr: 'A2', step: 2),
      ]),
      'A1',
    );
    expect(
      talksCourseCefrFrom(
        features: [
          _feature(id: 1, cefr: 'A1', step: 1, articleRead: true),
          _feature(id: 2, cefr: 'A2', step: 2),
        ],
        completedPracticeKeys: {'practice-A1-0'},
      ),
      'A2',
    );
  });

  test('defaults to course CEFR until the user overrides', () async {
    final controller = TalksCefrController(
      loadCourseCefr: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          'A2',
    );
    addTearDown(controller.dispose);

    await controller.bind(
      userId: 9,
      learningLanguageCode: 'lt',
      nativeLanguageCode: 'en',
    );
    expect(controller.effectiveCefr, 'A2');
    expect(controller.overrideCefr, isNull);

    await controller.setLevel('B1');
    expect(controller.effectiveCefr, 'B1');
    expect(controller.overrideCefr, 'B1');

    await controller.setLevel('A2');
    expect(controller.effectiveCefr, 'A2');
    expect(controller.overrideCefr, isNull);
  });

  test('override is remembered per learning language', () async {
    final controller = TalksCefrController(
      loadCourseCefr: ({
        required learningLanguageCode,
        required nativeLanguageCode,
      }) async =>
          'A1',
    );
    addTearDown(controller.dispose);

    await controller.bind(
      userId: 9,
      learningLanguageCode: 'lt',
      nativeLanguageCode: 'en',
    );
    await controller.setLevel('C1');

    await controller.bind(
      userId: 9,
      learningLanguageCode: 'de',
      nativeLanguageCode: 'en',
    );
    expect(controller.effectiveCefr, 'A1');
    expect(controller.overrideCefr, isNull);

    await controller.bind(
      userId: 9,
      learningLanguageCode: 'lt',
      nativeLanguageCode: 'en',
    );
    expect(controller.effectiveCefr, 'C1');
    expect(controller.overrideCefr, 'C1');
  });
}
