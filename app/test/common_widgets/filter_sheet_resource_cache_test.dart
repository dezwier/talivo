import 'dart:convert';
import 'dart:io';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet_resource_cache.dart';
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // No connection: every request ends in a NetworkException.
  http.runWithClient(ApiClient.new, () => MockClient((_) async => throw http.ClientException('offline')));

  final cache = FilterSheetResourceCache.instance;
  final topics = <Topic>[
    Topic(id: 1, name: 'A', createdByUserId: 10),
    Topic(id: 2, name: 'B', createdByUserId: 10),
  ];
  const langs = ['en', 'fr'];
  late Directory root;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    root = Directory.systemTemp.createTempSync('filter_sheet_cache_test');
    ApiResponseCache.debugUseDirectory(root);
  });

  tearDown(() {
    ApiResponseCache.debugUseDirectory(null);
    root.deleteSync(recursive: true);
  });

  /// Keeps [payload] as an entry older than every filter sheet ttl.
  Future<void> keep(String name, int userId, Object payload) async {
    await ApiResponseCache.instance.set(name, userId, jsonEncode(payload));
    final file = File('${root.path}/$userId/$name.json');
    final entry = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    entry['ts'] = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
    file.writeAsStringSync(jsonEncode(entry));
  }

  group('FilterSheetResourceCache.invalidateTopicCountsForUser', () {
    test('clears memory counts for the given user only', () {
      cache.putTopicCounts(1, langs, topics, {1: 5, 2: 3});
      cache.putTopicCounts(2, langs, topics, {1: 9, 2: 1});

      expect(cache.peekTopicCounts(1, langs, topics), isNotNull);
      expect(cache.peekTopicCounts(2, langs, topics), isNotNull);

      cache.invalidateTopicCountsForUser(1);

      expect(cache.peekTopicCounts(1, langs, topics), isNull);
      expect(cache.peekTopicCounts(2, langs, topics), isNotNull);
    });
  });

  test('the topic counts entry has the same name in every run', () {
    // A literal: a name seeded per run could not match it.
    expect(
      FilterSheetResourceCache.topicCountsStorageName(['fr', 'en'], [1, 2]),
      'filter_tc_3d0309d7',
    );
  });

  group('without a connection', () {
    test('topic counts are the kept ones', () async {
      final name = FilterSheetResourceCache.topicCountsStorageName(langs, [1, 2]);
      await keep(name, 3, {'1': 4, '2': 6});

      expect(await cache.readTopicCountsFromDisk(3, langs, topics), isNull);
      final counts = await cache.fetchTopicCounts(
        3,
        langs,
        topics,
        () async => throw NetworkException('offline'),
      );

      expect(counts, {1: 4, 2: 6});
      // Still old: the next one asks again.
      expect(await cache.readTopicCountsFromDisk(3, langs, topics), isNull);
    });

    test('language scripts are the kept ones', () async {
      final rows = [
        {'script_code': 'hira'},
        {'script_code': 'kana'},
      ];
      await keep('filter_lang_scripts_v3_ja', 0, rows);

      expect(await cache.readLanguageScriptsFromDisk('ja'), isNull);
      expect(await cache.loadLanguageScripts('ja'), rows);
      // Still there and still old: the failed request replaced nothing.
      expect(await cache.readLanguageScriptsFromDisk('ja'), isNull);
      expect(await cache.loadLanguageScripts('ja'), rows);
    });

    test('no language scripts are kept when the request fails and none were', () async {
      expect(await cache.loadLanguageScripts('sr'), isEmpty);
      expect(await cache.readLanguageScriptsFromDisk('sr', ttl: null), isNull);
      expect(cache.peekLanguageScripts('sr'), isNull);
    });
  });
}
