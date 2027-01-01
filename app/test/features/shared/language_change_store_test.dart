import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/data/language_change_store.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> write(int userId) => LanguageChangeStore.write(
        userId,
        native: 'en',
        learning: 'es',
        serverNative: 'nl',
        serverLearning: 'it',
      );

  test('a change written is read back for its user only, and gone after clear', () async {
    await write(7);
    expect(
      await LanguageChangeStore.read(7),
      (native: 'en', learning: 'es', serverNative: 'nl', serverLearning: 'it'),
    );
    expect(await LanguageChangeStore.waiting(7), isTrue);
    expect(await LanguageChangeStore.read(8), isNull);
    expect(await LanguageChangeStore.waiting(8), isFalse);

    await LanguageChangeStore.clear(8);
    expect(await LanguageChangeStore.waiting(7), isTrue);
    await LanguageChangeStore.clear(7);
    expect(await LanguageChangeStore.read(7), isNull);
    expect(await LanguageChangeStore.waiting(7), isFalse);
  });

  test('one that cannot be read is none', () async {
    SharedPreferences.setMockInitialValues({'language_change_v1_7': '{"native": 3'});
    expect(await LanguageChangeStore.read(7), isNull);
    expect(await LanguageChangeStore.waiting(7), isFalse);
  });
}
