import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/data/words_first_open_store.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    WordsFirstOpenStore.debugNewRun();
  });

  test('a language is first opened once: until the app starts again, then never more', () async {
    const store = WordsFirstOpenStore();
    expect(await store.isFirstOpen(7, 'el', kind: CardKind.words), isTrue);
    expect(await store.isFirstOpen(7, 'EL ', kind: CardKind.words), isTrue, reason: 'the same run: still the first time');

    WordsFirstOpenStore.debugNewRun();
    expect(await store.isFirstOpen(7, 'el', kind: CardKind.words), isFalse);
    expect(await store.isFirstOpen(7, 'el', kind: CardKind.words), isFalse);
  });

  test('each language and each user has a first time of its own', () async {
    const store = WordsFirstOpenStore();
    await store.isFirstOpen(7, 'el', kind: CardKind.words);
    WordsFirstOpenStore.debugNewRun();
    expect(await store.isFirstOpen(7, 'ja', kind: CardKind.words), isTrue);
    expect(await store.isFirstOpen(8, 'el', kind: CardKind.words), isTrue);
    expect(await store.isFirstOpen(7, 'el', kind: CardKind.words), isFalse);
  });

  test('no user or no language: the first time', () async {
    const store = WordsFirstOpenStore();
    expect(await store.isFirstOpen(null, 'el', kind: CardKind.words), isTrue);
    expect(await store.isFirstOpen(7, null, kind: CardKind.words), isTrue);
    expect(await store.isFirstOpen(7, ' ', kind: CardKind.words), isTrue);
  });

  test('Phrases has a first time of its own, also in the same run', () async {
    SharedPreferences.setMockInitialValues({'words_opened_7_el': true});
    const store = WordsFirstOpenStore();
    expect(await store.isFirstOpen(7, 'el', kind: CardKind.words), isFalse);
    expect(await store.isFirstOpen(7, 'el', kind: CardKind.sentences), isTrue);
    expect((await SharedPreferences.getInstance()).getBool('words_opened_7_el_sentences'), isTrue);
  });
}
