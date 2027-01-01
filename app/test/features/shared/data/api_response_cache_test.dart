import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final cache = ApiResponseCache.instance;
  late Directory root;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('api_cache_test');
    ApiResponseCache.debugUseDirectory(root);
  });

  tearDown(() {
    ApiResponseCache.debugUseDirectory(null);
    if (root.existsSync()) root.deleteSync(recursive: true); // clearAll removes it
  });

  File fileOf(String name, int userId) => File('${root.path}/$userId/$name.json');

  void backdate(String name, int userId, Duration age) {
    final file = fileOf(name, userId);
    final entry = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    entry['ts'] = DateTime.now().subtract(age).toIso8601String();
    file.writeAsStringSync(jsonEncode(entry));
  }

  test('an entry is returned whatever its age when no ttl is given', () async {
    await cache.set('profile', 7, '{"a":1}');
    backdate('profile', 7, const Duration(days: 40));
    expect(await cache.get('profile', 7), '{"a":1}');
    expect(await cache.get('profile', 7, ttl: const Duration(hours: 18)), isNull);
  });

  test('a file that cannot be read is no entry', () async {
    await cache.set('topics', 7, '{"a":1}');
    fileOf('topics', 7).writeAsStringSync('{"data": "{\\"a\\"');
    expect(await cache.get('topics', 7), isNull);
  });

  test('a write is whole or absent', () async {
    await cache.set('pack', 7, 'old');
    // set writes <name>.json.tmp and renames it: a leftover .tmp is never read
    File('${fileOf('pack', 7).path}.tmp').writeAsStringSync('half');
    expect(await cache.get('pack', 7), 'old');
  });

  test('one user sees nothing of another', () async {
    await cache.set('profile', 7, 'seven');
    expect(await cache.get('profile', 8), isNull);
    await cache.clearForUser(7);
    expect(await cache.get('profile', 7), isNull);
  });

  test('entries left in SharedPreferences are removed once', () async {
    SharedPreferences.setMockInitialValues({'api_cache_profile_7': 'x', 'lesson_outbox_v1': '[]'});
    await cache.get('profile', 7);
    await pumpEventQueue(); // the read does not wait for it
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'lesson_outbox_v1'});
  });

  test('a name is made safe for a file name', () async {
    await cache.set('a/b c', 7, 'x');
    expect(fileOf('a_b_c', 7).existsSync(), isTrue);
    expect(await cache.get('a/b c', 7), 'x');
  });

  test('a removed entry is gone, and clearAll removes every user', () async {
    await cache.set('profile', 7, 'seven');
    await cache.set('topics', 7, 'decks');
    await cache.set('profile', 8, 'eight');
    await cache.remove('profile', 7);
    expect(await cache.get('profile', 7), isNull);
    expect(await cache.get('topics', 7), 'decks');
    await cache.clearAll();
    expect(await cache.get('topics', 7), isNull);
    expect(await cache.get('profile', 8), isNull);
  });

  test('topic counts go for one user, a breakdown of a lemma for every user', () async {
    await cache.set('filter_tc_1_2', 7, 'x');
    await cache.set('filter_tc_1_2', 8, 'x');
    await cache.set('gb_5_en', 7, 'x');
    await cache.set('gb_5_fr', 8, 'x');
    await cache.set('gb_51_en', 7, 'x');

    await cache.removeFilterTopicCountsForUser(7);
    await cache.removeGrammarBreakdownForLemma(5);

    expect(await cache.get('filter_tc_1_2', 7), isNull);
    expect(await cache.get('filter_tc_1_2', 8), 'x');
    expect(await cache.get('gb_5_en', 7), isNull);
    expect(await cache.get('gb_5_fr', 8), isNull);
    expect(await cache.get('gb_51_en', 7), 'x');
  });

  test('patch with orElse keeps what it makes when nothing that can be read is kept; without it, nothing', () async {
    await cache.patch('cards', 7, (json) => json['a'] = 1);
    expect(await cache.get('cards', 7), isNull);
    await cache.patch('cards', 7, (json) => json['a'] = 1, orElse: () => {});
    await cache.patch('cards', 7, (json) => json['b'] = 2, orElse: () => {});
    expect(await cache.getParsed('cards', 7, (json) => json), {'a': 1, 'b': 2});
    await cache.set('cards', 7, '[1]');
    await cache.patch('cards', 7, (json) => json['c'] = 3, orElse: () => {});
    expect(await cache.getParsed('cards', 7, (json) => json), {'c': 3});
  });

  group('a changed card in the kept Cards lists', () {
    const enFr = (native: 'en', learning: 'fr');
    final wordsEnFr = CardsListStore.nameOf(CardKind.words, 'en', 'fr');
    final phrasesEnFr = CardsListStore.nameOf(CardKind.sentences, 'en', 'fr');
    final wordsEnEs = CardsListStore.nameOf(CardKind.words, 'en', 'es');

    Map<String, dynamic> card(int id, CardKind kind, [String term = 'old']) =>
        {'concept_id': id, 'kind': kind.apiValue, 'concept_term': term};

    /// The cards of an entry as `id:term`, after its total.
    Future<List<Object?>?> listed(String name) => cache.getParsed(
        name,
        7,
        (json) => [
              json['total'],
              for (final item in json['items'] as List) '${item['concept_id']}:${item['concept_term']}',
            ]);

    Future<void> keepFirstPage(String name, String learning, List<Map<String, dynamic>> items) =>
        cache.set(name, 7, {
          'lang_native': 'en',
          'lang_learning': learning,
          'request': 'r',
          'items': items,
          'page': 1,
          'total': items.length,
          'has_next': false,
        });

    setUp(() async {
      final words = [card(1, CardKind.words), card(2, CardKind.words)];
      final phrases = [card(3, CardKind.sentences)];
      await keepFirstPage('dictionary_en_fr', 'fr', words);
      await keepFirstPage('dictionary_en_fr_sentences', 'fr', phrases);
      await CardsListStore.write(userId: 7, kind: CardKind.words, native: 'en', learning: 'fr', items: words);
      await CardsListStore.write(userId: 7, kind: CardKind.sentences, native: 'en', learning: 'fr', items: phrases);
      await CardsListStore.write(userId: 7, kind: CardKind.words, native: 'en', learning: 'es', items: words);
    });

    test('an updated card replaces itself only in the lists of its subject and pair', () async {
      await cache.upsertDictionaryConcept(7, card(2, CardKind.words, 'new'), pair: enFr);

      expect(await listed('dictionary_en_fr'), [2, '1:old', '2:new']);
      expect(await listed(wordsEnFr), [2, '1:old', '2:new']);
      expect(await listed(wordsEnEs), [2, '1:old', '2:old']);
      expect(await listed('dictionary_en_fr_sentences'), [1, '3:old']);
      expect(await listed(phrasesEnFr), [1, '3:old']);
    });

    test('a new card goes into the lists of its subject and pair only', () async {
      await cache.upsertDictionaryConcept(7, card(4, CardKind.sentences, 'new'), pair: enFr);

      expect(await listed('dictionary_en_fr_sentences'), [2, '4:new', '3:old']);
      expect(await listed(phrasesEnFr), [2, '4:new', '3:old']);
      expect(await listed('dictionary_en_fr'), [2, '1:old', '2:old']);
      expect(await listed(wordsEnFr), [2, '1:old', '2:old']);
      expect(await listed(wordsEnEs), [2, '1:old', '2:old']);
    });

    test('a card moved to Phrases leaves the Words lists and is in the Phrases lists', () async {
      await cache.upsertDictionaryConcept(7, card(2, CardKind.sentences, 'new'), pair: enFr);

      expect(await listed('dictionary_en_fr'), [1, '1:old']);
      expect(await listed(wordsEnFr), [1, '1:old']);
      expect(await listed(wordsEnEs), [1, '1:old'], reason: 'the subject is of the card, in every pair');
      expect(await listed('dictionary_en_fr_sentences'), [2, '2:new', '3:old']);
      expect(await listed(phrasesEnFr), [2, '2:new', '3:old']);
    });

    test('a deleted card leaves every list', () async {
      expect(await cache.removeConceptFromDictionary(7, 2), isTrue);

      expect(await listed('dictionary_en_fr'), [1, '1:old']);
      expect(await listed(wordsEnFr), [1, '1:old']);
      expect(await listed(wordsEnEs), [1, '1:old']);
      expect(await listed('dictionary_en_fr_sentences'), [1, '3:old']);
      expect(await listed(phrasesEnFr), [1, '3:old']);
      expect(await cache.removeConceptFromDictionary(7, 2), isFalse);
    });

    test('a changed card does not make the whole list count as just fetched', () async {
      final at = DateTime(2026, 12, 31);
      await CardsListStore.write(
          userId: 7, kind: CardKind.words, native: 'en', learning: 'fr', items: [card(1, CardKind.words)], now: at);
      await cache.upsertDictionaryConcept(7, card(1, CardKind.words, 'new'), pair: enFr);
      expect(await CardsListStore.fetchedAt(userId: 7, kind: CardKind.words, native: 'en', learning: 'fr'), at);
    });
  });
}
