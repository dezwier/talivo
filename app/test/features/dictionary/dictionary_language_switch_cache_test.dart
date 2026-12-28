import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('dictionary pair-scoped cache', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('stores and reads language-scoped dictionary payload', () async {
      const userId = 7;
      const cacheName = 'dictionary_lt_fr';
      final payload = jsonEncode({
        'lang_learning': 'fr',
        'lang_native': 'lt',
        'items': [
          {'concept_id': 1, 'cards': <dynamic>[]},
        ],
        'page': 1,
        'total': 1,
        'has_next': false,
      });

      await ApiResponseCache.instance.set(cacheName, userId, payload);
      final raw = await ApiResponseCache.instance.get(cacheName, userId);
      expect(raw, isNotNull);
      final decoded = jsonDecode(raw!) as Map<String, dynamic>;
      expect(decoded['lang_learning'], 'fr');
      expect(decoded['lang_native'], 'lt');
      expect((decoded['items'] as List).single['concept_id'], 1);
    });

    test('different learning language uses a different cache key', () async {
      const userId = 7;
      await ApiResponseCache.instance.set(
        'dictionary_lt_fr',
        userId,
        jsonEncode({
          'lang_learning': 'fr',
          'lang_native': 'lt',
          'items': <dynamic>[],
          'page': 1,
          'total': 0,
          'has_next': false,
        }),
      );

      final other =
          await ApiResponseCache.instance.get('dictionary_lt_it', userId);
      expect(other, isNull);
    });

    test('a refreshed card goes into the cached list of its own kind only', () async {
      const userId = 7;
      Future<List<Object?>> ids(String name) async {
        final raw = await ApiResponseCache.instance.get(name, userId);
        final items = (jsonDecode(raw!) as Map<String, dynamic>)['items'] as List;
        return [for (final item in items) (item as Map)['concept_id']];
      }

      for (final name in ['dictionary_en_it', 'dictionary_en_it_sentences']) {
        await ApiResponseCache.instance.set(name, userId, jsonEncode({'items': <dynamic>[], 'total': 0}));
      }
      await ApiResponseCache.instance.upsertDictionaryConcept(userId, {'concept_id': 1, 'kind': 'words'});
      await ApiResponseCache.instance.upsertDictionaryConcept(userId, {'concept_id': 2, 'kind': 'sentences'});

      expect(await ids('dictionary_en_it'), [1]);
      expect(await ids('dictionary_en_it_sentences'), [2]);
    });
  });
}
