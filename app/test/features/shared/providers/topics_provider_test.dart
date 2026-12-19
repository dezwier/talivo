import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/topics_provider.dart';

User _user(int id) => User(
      id: id,
      username: 'tester$id',
      email: 'tester$id@example.com',
      langNative: 'en',
      createdAt: '2026-01-01T00:00:00Z',
    );

Topic _topic(int id) => Topic.fromJson({'id': id, 'name': 'Deck $id', 'created_by_user_id': 1});

/// Lets the provider's queued loads (cache read, fetch) run.
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a failed refresh keeps the topics there are', () async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(1));
    var fail = false;
    final provider = TopicsProvider(auth, fetchTopics: ({int? userId}) async {
      if (fail) throw Exception('offline');
      return [_topic(10), _topic(11)];
    });
    await provider.whenFirstLoadCompleted;
    await _settle();
    expect(provider.topics.map((t) => t.id), [10, 11]);

    fail = true;
    await provider.refresh();
    expect(provider.topics.map((t) => t.id), [10, 11]);
    expect(provider.errorMessage, isNotNull);
    expect(provider.isLoading, isFalse);
    provider.dispose();
  });

  test("a load that ends after another user signed in is dropped", () async {
    final auth = AuthProvider()..debugSetCurrentUserForTest(_user(1));
    final pending = <int?, Completer<List<Topic>>>{};
    final provider = TopicsProvider(auth, fetchTopics: ({int? userId}) {
      return (pending[userId] = Completer<List<Topic>>()).future;
    });
    await _settle();
    expect(pending.keys, [1]);

    auth.debugSetCurrentUserForTest(_user(2));
    await _settle();
    expect(pending.keys, containsAll([1, 2]));

    pending[2]!.complete([_topic(20)]);
    await _settle();
    pending[1]!.complete([_topic(10)]);
    await _settle();
    expect(provider.topics.map((t) => t.id), [20]);
    provider.dispose();
  });
}
