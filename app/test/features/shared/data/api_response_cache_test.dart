import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/data/api_response_cache.dart';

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
}
