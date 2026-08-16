import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/dictionary/data/dictionary_service.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_controller.dart';
import 'package:archipelago/src/features/dictionary/presentation/controllers/dictionary_request_scope.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('dictionaryRequestScope', () {
    test('normalizes codes and builds a pair-scoped cache name', () {
      final scope = dictionaryRequestScope(
        userId: 7,
        learning: ' FR ',
        native: 'Lt',
      );
      expect(scope.learning, 'fr');
      expect(scope.native, 'lt');
      expect(scope.cacheName, 'dictionary_lt_fr');
    });

    test('sameAs is false when learning language differs', () {
      final french = dictionaryRequestScope(
        userId: 7,
        learning: 'fr',
        native: 'lt',
      );
      final italian = dictionaryRequestScope(
        userId: 7,
        learning: 'it',
        native: 'lt',
      );
      expect(french.sameAs(italian), isFalse);
    });

    test('sameAs is false when user differs', () {
      final userA = dictionaryRequestScope(
        userId: 1,
        learning: 'fr',
        native: 'lt',
      );
      final userB = dictionaryRequestScope(
        userId: 2,
        learning: 'fr',
        native: 'lt',
      );
      expect(userA.sameAs(userB), isFalse);
    });
  });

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
  });

  group('DictionaryController stale fetch guard', () {
    late _ControllableAuthProvider auth;
    late _FakeDictionaryService service;
    late DictionaryController controller;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      auth = _ControllableAuthProvider();
      auth.setCurrentUser(_testUser(learning: 'fr'));
      service = _FakeDictionaryService();
      controller = DictionaryController(auth, dictionaryService: service);
    });

    tearDown(() {
      controller.dispose();
    });

    test('in-flight fetch after language switch does not apply or poison cache',
        () async {
      final refreshFuture = controller.refresh();
      await _waitForPending(service);
      final first = service.pending.removeAt(0);

      auth.setCurrentUser(_testUser(learning: 'it'));

      first.complete(_dictionaryPayload(conceptId: 111));
      await refreshFuture;

      expect(controller.pairedItems, isEmpty);
      expect(
        await ApiResponseCache.instance.get('dictionary_lt_it', 1),
        isNull,
      );
      expect(
        await ApiResponseCache.instance.get('dictionary_lt_fr', 1),
        isNull,
      );
    });

    test('current fetch applies items and writes the request pair cache',
        () async {
      final refreshFuture = controller.refresh();
      await _waitForPending(service);
      service.pending.removeAt(0).complete(_dictionaryPayload(conceptId: 222));
      await refreshFuture;

      expect(controller.pairedItems, hasLength(1));
      expect(controller.pairedItems.single.conceptId, 222);

      final cached =
          await ApiResponseCache.instance.get('dictionary_lt_fr', 1);
      expect(cached, isNotNull);
      final decoded = jsonDecode(cached!) as Map<String, dynamic>;
      expect(decoded['lang_learning'], 'fr');
      expect(decoded['lang_native'], 'lt');
      expect((decoded['items'] as List).single['concept_id'], 222);
    });
  });
}

Future<void> _waitForPending(_FakeDictionaryService service) async {
  for (var i = 0; i < 20; i++) {
    if (service.pending.isNotEmpty) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('dictionary fetch was not started');
}

User _testUser({required String learning}) {
  return User(
    id: 1,
    username: 'tester',
    email: 'tester@example.com',
    langNative: 'lt',
    langLearning: learning,
    createdAt: '2026-01-01T00:00:00Z',
  );
}

Map<String, dynamic> _dictionaryPayload({required int conceptId}) {
  return {
    'items': [
      {
        'concept_id': conceptId,
        'cards': <dynamic>[],
      },
    ],
    'page': 1,
    'total': 1,
    'has_next': false,
  };
}

class _ControllableAuthProvider extends AuthProvider {
  User? _testUserOverride;

  @override
  User? get currentUser => _testUserOverride;

  void setCurrentUser(User? user) {
    _testUserOverride = user;
    notifyListeners();
  }
}

class _FakeDictionaryService extends DictionaryService {
  _FakeDictionaryService() : super(ApiClient());

  final List<Completer<Map<String, dynamic>>> pending =
      <Completer<Map<String, dynamic>>>[];

  @override
  Future<int> getConceptCountTotal({int? userId}) async => 0;

  @override
  Future<Map<String, dynamic>> getDictionary({
    int? userId,
    int page = 1,
    int pageSize = 20,
    String sortBy = 'alphabetical',
    String? alphabeticalSortLanguage,
    String? search,
    List<String> visibleLanguageCodes = const [],
    List<int> topicIds = const [],
    bool includeWithoutTopic = false,
    int? hasImages,
    int? hasAudio,
    int? isComplete,
    String? leitnerBins,
    String? learningStatus,
  }) {
    final completer = Completer<Map<String, dynamic>>();
    pending.add(completer);
    return completer.future;
  }
}
