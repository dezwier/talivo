import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/dictionary/data/cards_list_store.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';

import '../../support/kept_cards_list.dart';

Map<String, dynamic> _item(int id) => {'concept_id': id, 'kind': 'words', 'lemmas': <Object>[], 'term': 'x' * 300};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('cards_list');
    ApiResponseCache.debugUseDirectory(root);
  });

  tearDown(() => root.deleteSync(recursive: true));

  List<String> files() => [
        for (final file in root.listSync(recursive: true).whereType<File>()) file.uri.pathSegments.last,
      ];

  Future<bool> write(
    List<int> ids, {
    int userId = 1,
    CardKind kind = CardKind.words,
    Duration? age,
    bool Function()? unless,
  }) async {
    final written = await CardsListStore.write(
      userId: userId,
      kind: kind,
      native: 'en',
      learning: 'fr',
      items: [for (final id in ids) _item(id)],
      unless: unless,
    );
    if (age != null) ageKeptCards(age, userId: userId, kind: kind);
    return written;
  }

  Future<List<Object?>?> read({int userId = 1, CardKind kind = CardKind.words, String learning = 'fr'}) async =>
      (await CardsListStore.read(userId: userId, kind: kind, native: 'en', learning: learning))
          ?.map((item) => item.conceptId)
          .toList();

  Future<bool> due({int userId = 1, CardKind kind = CardKind.words}) =>
      CardsListStore.isDue(userId: userId, kind: kind, native: 'en', learning: 'fr');

  test('a list written is read back, per user, subject and pair', () async {
    expect(await write([7]), isTrue);

    final kept = await CardsListStore.read(userId: 1, kind: CardKind.words, native: 'EN', learning: ' fr');
    expect(kept!.single.conceptId, 7);
    expect(await read(userId: 2), isNull);
    expect(await read(kind: CardKind.sentences), isNull);
    expect(await read(learning: 'es'), isNull);
  });

  test('a list too large for the UI thread is the same after it was written and read', () async {
    final ids = [for (var id = 500; id > 0; id--) id];
    expect(await write(ids), isTrue);
    expect(await read(), ids);
    expect(files(), ['cards_all_en_fr.json']);
  });

  test('its name is none of the first pages\', which are patched', () async {
    for (final kind in CardKind.values) {
      expect(CardsListStore.nameOf(kind, 'EN', 'fr'), 'cards_all${kind.storageSuffix}_en_fr');
      await write([7], kind: kind);
    }
    await ApiResponseCache.instance.removeConceptFromDictionary(1, 7);
    await ApiResponseCache.instance.upsertDictionaryConcept(1, {'concept_id': 8, 'kind': 'words'});
    expect(await read(), [7]);
    expect(await read(kind: CardKind.sentences), [7]);
  });

  for (final count in [1, 30]) {
    test('a write called off at the last moment leaves the list and its time as they were ($count cards)', () async {
      await write([7], age: const Duration(hours: 1));
      Future<DateTime?> time() =>
          ApiResponseCache.instance.writtenAt(CardsListStore.nameOf(CardKind.words, 'en', 'fr'), 1);
      final at = await time();
      expect(await write([for (var id = 0; id < count; id++) id], unless: () => true), isFalse);
      expect(await read(), [7]);
      expect(await time(), at);
      expect(files(), ['cards_all_en_fr.json']);
    });
  }

  test('a file that cannot be read counts as none', () async {
    for (final unreadable in ['half', '[1]', '{"items": [1]}', '{"items": null}', jsonEncode('x' * 100000)]) {
      await ApiResponseCache.instance.set(CardsListStore.nameOf(CardKind.words, 'en', 'fr'), 1, unreadable);
      expect(await read(), isNull);
    }
  });

  group('a list is due', () {
    test('when it was never fetched, and not once it was', () async {
      expect(await due(), isTrue);
      await write([7]);
      expect(await due(), isFalse);
      expect(await due(kind: CardKind.sentences), isTrue);
      expect(await due(userId: 2), isTrue);
    });

    test('when it is a day old', () async {
      await write([7], age: const Duration(hours: 23));
      expect(await due(), isFalse);
      await write([7], age: const Duration(hours: 24));
      expect(await due(), isTrue);
    });

    test('when a card changed since it was fetched, for that user only', () async {
      await write([7]);
      await write([7], userId: 2);
      await write([7], kind: CardKind.sentences);
      await CardsListStore.markDue(1);
      expect(await due(), isTrue);
      expect(await due(kind: CardKind.sentences), isTrue);
      expect(await due(userId: 2), isFalse);

      await nextSecond();
      await write([7]);
      expect(await due(), isFalse);
    });

    test('when its time is still to come', () async {
      await write([7], age: const Duration(hours: -1));
      expect(await due(), isTrue);
    });

    test('once only, when the last change was noted by a clock ahead', () async {
      final ahead = DateTime.now().add(const Duration(days: 3)).microsecondsSinceEpoch;
      SharedPreferences.setMockInitialValues({'cards_lists_due_v1_1': ahead});
      expect(await due(), isTrue);
      await nextSecond();
      await write([7]);
      expect(await due(), isFalse);
    });

    test('when signing out removed the file', () async {
      await write([7]);
      await ApiResponseCache.instance.clearForUser(1);
      expect(await due(), isTrue);
    });
  });
}
