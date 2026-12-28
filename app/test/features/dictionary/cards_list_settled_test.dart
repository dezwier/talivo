import 'package:archipelago/src/features/dictionary/presentation/cards_list_settled.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:flutter_test/flutter_test.dart';

bool placeholders({
  bool isLoggedIn = true,
  bool deferLoad = false,
  bool loadStarted = true,
  bool loadCompleted = true,
  bool isLoading = false,
  bool languageSwitching = false,
  bool hasItems = false,
}) =>
    showCardsLoadingPlaceholders(
      isLoggedIn: isLoggedIn,
      deferLoad: deferLoad,
      loadStarted: loadStarted,
      loadCompleted: loadCompleted,
      isLoading: isLoading,
      languageSwitching: languageSwitching,
      hasItems: hasItems,
    );

void main() {
  group('Cards loading placeholders', () {
    test('a new learner\'s first language: placeholders, never "No cards yet"',
        () {
      // Loaded empty under the language picker, then switching to the new language.
      expect(placeholders(languageSwitching: true), isTrue);
    });

    test('switching language with cards on screen keeps those cards', () {
      expect(placeholders(languageSwitching: true, hasItems: true), isFalse);
    });

    test('before the first page and while loading an empty list', () {
      expect(placeholders(loadCompleted: false), isTrue);
      expect(placeholders(isLoading: true), isTrue);
    });

    test('loaded and empty: the empty view, not placeholders', () {
      expect(placeholders(), isFalse);
    });

    test('logged out: never', () {
      expect(placeholders(isLoggedIn: false, loadCompleted: false), isFalse);
    });

    test('deferred load started but not done', () {
      expect(
          placeholders(deferLoad: true, loadCompleted: false, hasItems: true),
          isTrue);
    });
  });

  group('CardsListSettled', () {
    tearDown(CardsListSettled.debugReset);

    test('settles only once loaded and not mid language switch', () {
      expect(
          cardsListSettledFor(
              isLoggedIn: true,
              loadCompleted: true,
              isLoading: false,
              languageSwitching: false),
          isTrue);
      expect(
          cardsListSettledFor(
              isLoggedIn: true,
              loadCompleted: true,
              isLoading: false,
              languageSwitching: true),
          isFalse);
      expect(
          cardsListSettledFor(
              isLoggedIn: true,
              loadCompleted: false,
              isLoading: false,
              languageSwitching: false),
          isFalse);
      expect(
          cardsListSettledFor(
              isLoggedIn: true,
              loadCompleted: true,
              isLoading: true,
              languageSwitching: false),
          isFalse);
    });

    test('waitUntilSettled returns once settled long enough', () async {
      CardsListSettled.report(CardKind.words, settled: false);
      var done = false;
      final wait = CardsListSettled.waitUntilSettled(
        CardKind.words,
        poll: const Duration(milliseconds: 5),
        settleFor: const Duration(milliseconds: 20),
        timeout: const Duration(seconds: 5),
      ).then((_) => done = true);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(done, isFalse);
      CardsListSettled.report(CardKind.words, settled: true);
      await wait;
      expect(done, isTrue);
    });

    test('waitUntilSettled gives up after the timeout', () async {
      CardsListSettled.report(CardKind.words, settled: false);
      final sw = Stopwatch()..start();
      await CardsListSettled.waitUntilSettled(
        CardKind.words,
        poll: const Duration(milliseconds: 5),
        settleFor: const Duration(milliseconds: 20),
        timeout: const Duration(milliseconds: 60),
      );
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });

    test('the Words list does not wait for the Phrases one', () async {
      CardsListSettled.report(CardKind.sentences, settled: false);
      final sw = Stopwatch()..start();
      await CardsListSettled.waitUntilSettled(
        CardKind.words,
        poll: const Duration(milliseconds: 5),
        settleFor: const Duration(milliseconds: 20),
        timeout: const Duration(seconds: 5),
      );
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });
}
