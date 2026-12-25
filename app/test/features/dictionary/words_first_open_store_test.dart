import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/data/words_first_open_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WordsFirstOpenStore.debugNewRun();
  });

  test('a language is first opened once: until the app starts again, then never more', () async {
    const store = WordsFirstOpenStore();
    expect(await store.isFirstOpen(7, 'el'), isTrue);
    expect(await store.isFirstOpen(7, 'EL '), isTrue, reason: 'the same run: still the first time');

    WordsFirstOpenStore.debugNewRun();
    expect(await store.isFirstOpen(7, 'el'), isFalse);
    expect(await store.isFirstOpen(7, 'el'), isFalse);
  });

  test('each language and each user has a first time of its own', () async {
    const store = WordsFirstOpenStore();
    await store.isFirstOpen(7, 'el');
    WordsFirstOpenStore.debugNewRun();
    expect(await store.isFirstOpen(7, 'ja'), isTrue);
    expect(await store.isFirstOpen(8, 'el'), isTrue);
    expect(await store.isFirstOpen(7, 'el'), isFalse);
  });

  test('no user or no language: the first time', () async {
    const store = WordsFirstOpenStore();
    expect(await store.isFirstOpen(null, 'el'), isTrue);
    expect(await store.isFirstOpen(7, null), isTrue);
    expect(await store.isFirstOpen(7, ' '), isTrue);
  });
}
