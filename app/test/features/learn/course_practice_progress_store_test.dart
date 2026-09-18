import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_practice_progress_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pairKey normalizes and rejects empty codes', () {
    expect(
      CoursePracticeProgressStore.pairKey(
        learningLanguageCode: ' IT ',
        nativeLanguageCode: 'En',
      ),
      'it::en',
    );
    expect(
      CoursePracticeProgressStore.pairKey(
        learningLanguageCode: '',
        nativeLanguageCode: 'en',
      ),
      isNull,
    );
  });

  test('shouldPersistCompletion rejects a finish after the pair changes', () {
    final opened = CoursePracticeProgressStore.pairKey(
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
    );
    expect(
      CoursePracticeProgressStore.shouldPersistCompletion(
        openedPairKey: opened,
        currentLearningLanguageCode: 'it',
        currentNativeLanguageCode: 'en',
      ),
      isTrue,
    );
    expect(
      CoursePracticeProgressStore.shouldPersistCompletion(
        openedPairKey: opened,
        currentLearningLanguageCode: 'fr',
        currentNativeLanguageCode: 'en',
      ),
      isFalse,
    );
    expect(
      CoursePracticeProgressStore.shouldPersistCompletion(
        openedPairKey: null,
        currentLearningLanguageCode: 'it',
        currentNativeLanguageCode: 'en',
      ),
      isFalse,
    );
  });

  test('splitPair round-trips pairKey', () {
    final key = CoursePracticeProgressStore.pairKey(
      learningLanguageCode: 'IT',
      nativeLanguageCode: 'en',
    );
    final parts = CoursePracticeProgressStore.splitPair(key);
    expect(parts?.learning, 'it');
    expect(parts?.native, 'en');
    expect(CoursePracticeProgressStore.splitPair(null), isNull);
    expect(CoursePracticeProgressStore.splitPair('it'), isNull);
  });

  test('finish writes to the opened pair even if the UI pair changed',
      () async {
    SharedPreferences.setMockInitialValues({});

    await CoursePracticeProgressStore.save(
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
      keys: {'a1.practice'},
    );

    final openedPair = CoursePracticeProgressStore.pairKey(
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
    );
    final opened = CoursePracticeProgressStore.splitPair(openedPair)!;
    final persisted = await CoursePracticeProgressStore.load(
      learningLanguageCode: opened.learning,
      nativeLanguageCode: opened.native,
    );
    final next = {...persisted, 'a2.practice'};
    await CoursePracticeProgressStore.save(
      learningLanguageCode: opened.learning,
      nativeLanguageCode: opened.native,
      keys: next,
    );

    expect(
      CoursePracticeProgressStore.shouldPersistCompletion(
        openedPairKey: openedPair,
        currentLearningLanguageCode: 'fr',
        currentNativeLanguageCode: 'en',
      ),
      isFalse,
    );

    final italian = await CoursePracticeProgressStore.load(
      learningLanguageCode: 'it',
      nativeLanguageCode: 'en',
    );
    final french = await CoursePracticeProgressStore.load(
      learningLanguageCode: 'fr',
      nativeLanguageCode: 'en',
    );
    expect(italian, {'a1.practice', 'a2.practice'});
    expect(french, isEmpty);
  });
}
