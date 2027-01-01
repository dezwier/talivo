import 'dart:convert';

import 'package:archipelago/src/features/course/data/theory_card_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theory_card_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> put(List<int> ids, {int userId = 7, String learning = 'fr', String? title, Set<int>? only, bool all = false}) =>
      TheoryCardStore.put(
        userId: userId,
        nativeLanguage: 'en',
        learningLanguage: learning,
        cards: [for (final id in ids) ruleFirstJson(id: id, title: title ?? 'Card $id')],
        only: only,
        all: all,
      );
  Future<Map<int, String>> titles({int userId = 7, String learning = 'fr'}) async => {
        for (final MapEntry(:key, :value)
            in (await TheoryCardStore.read(userId: userId, nativeLanguage: ' EN', learningLanguage: learning)).entries)
          key: value.content.title,
      };
  Future<DateTime?> writtenAt() => TheoryCardStore.writtenAt(userId: 7, nativeLanguage: 'en', learningLanguage: 'fr');
  Future<void> write(Object data) => ApiResponseCache.instance.set('course_cards_en_fr', 7, data);

  test('cards are kept per user and pair; another user reads none', () async {
    await put([1, 2]);
    expect(await titles(), {1: 'Card 1', 2: 'Card 2'});
    expect(await titles(userId: 8), isEmpty);
    expect(await titles(learning: 'it'), isEmpty);
  });

  test('put adds cards and replaces those it has', () async {
    await put([1, 2]);
    await put([2, 3], title: 'new');
    expect(await titles(), {1: 'Card 1', 2: 'new', 3: 'new'});
  });

  test('put with only drops the cards that are not in it', () async {
    await put([1, 2, 3]);
    await put([4], only: {2, 4});
    expect(await titles(), {2: 'Card 2', 4: 'Card 4'});
  });

  test('two puts at the same time both stay', () async {
    await Future.wait([put([1]), put([2])]);
    await Future.wait([put([3]), put([4])]);
    expect((await titles()).keys, {1, 2, 3, 4});
  });

  test('a file that cannot be read gives no cards, and the next put replaces it', () async {
    for (final broken in ['x', '[1]', '{"cards": 3}', '{"cards": {"1": {"id": 1']) {
      await write(broken);
      expect(await titles(), isEmpty);
      expect(await writtenAt(), isNull);
      await put([1]);
      expect(await titles(), {1: 'Card 1'}, reason: broken);
    }
  });

  test('a card that cannot be read is left out', () async {
    await write(jsonEncode({
      'written_at': DateTime.now().toIso8601String(),
      'cards': {'1': ruleFirstJson(id: 1, title: 'Card 1'), '2': 'x', 'y': ruleFirstJson(id: 3), '4': null},
    }));
    expect(await titles(), {1: 'Card 1'});
  });

  test('written at: when the cards were last all fetched, not when one was added', () async {
    expect(await writtenAt(), isNull);
    final old = DateTime(2026, 1, 1);
    await put([1]);
    expect((await writtenAt())!.isAfter(old), isTrue);
    await write({'written_at': old.toIso8601String(), 'cards': <String, dynamic>{}});
    await put([2]);
    expect(await writtenAt(), old);
    await put([3], all: true);
    expect((await writtenAt())!.isAfter(old), isTrue);
  });
}
