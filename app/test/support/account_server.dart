import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// The account as the API has it, and the requests about it. The app has one [ApiClient], made on
/// first use: create this before anything else touches it (at the top of `main`).
class AccountServer {
  AccountServer() {
    http.runWithClient(ApiClient.new, () => MockClient(_answer));
  }

  /// The user of the API, as JSON.
  late Map<String, dynamic> user;

  /// The account requests, oldest first: `languages en-es`, `profile`, `firebase` or `goal`.
  final List<String> requests = [];

  /// The path of every request, oldest first.
  final List<String> paths = [];

  /// No connection: every request fails.
  bool offline = false;

  /// What a change of the languages fails with; null: it is taken.
  int? languagesStatus;

  /// Requests (by their name without a pair) that wait for this before they are answered, with
  /// what the API had when they came.
  final Map<String, Completer<void>> holding = {};

  /// The languages `GET /languages` answers with.
  List<Map<String, dynamic>> languages = [];

  /// The cards every `POST /dictionary` answers with.
  List<Map<String, dynamic>> cards = [];

  void reset() {
    cards = [];
    user = userJson(7);
    requests.clear();
    paths.clear();
    offline = false;
    languagesStatus = null;
    holding.clear();
    languages = [];
  }

  static Map<String, dynamic> userJson(int id, {String native = 'en', String learning = 'it'}) => {
        'id': id,
        'username': 'tester$id',
        'email': 'tester$id@example.com',
        'lang_native': native,
        'lang_learning': learning,
        'created_at': '2026-01-01T00:00:00Z',
      };

  int get languageRequests => requests.where((name) => name.startsWith('languages')).length;

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    paths.add(path);
    if (path.endsWith('/auth/update-languages')) {
      final sent = jsonDecode(request.body) as Map<String, dynamic>;
      requests.add('languages ${sent['lang_native'] ?? ''}-${sent['lang_learning'] ?? ''}');
      if (offline) throw http.ClientException('offline');
      final status = languagesStatus;
      if (status != null) {
        await holding['languages']?.future;
        return _json({'detail': 'refused'}, status);
      }
      user = {...user, ...sent};
      return _user('languages');
    }
    if (path.endsWith('/languages')) {
      await holding['language list']?.future;
      if (offline) throw http.ClientException('offline');
      return _json({'languages': languages});
    }
    if (path.endsWith('/dictionary')) {
      if (offline) throw http.ClientException('offline');
      return _json({'items': cards, 'total': cards.length, 'page': 1, 'page_size': 20, 'has_next': false, 'has_previous': false});
    }
    final name = switch (path.split('/').last) {
      'update-profile' => 'profile',
      'update-daily-goal' => 'goal',
      'firebase' => 'firebase',
      _ => null,
    };
    if (name == null) return _json({'detail': 'not mocked'}, 404);
    requests.add(name);
    if (offline) throw http.ClientException('offline');
    return _user(name);
  }

  Future<http.Response> _user(String name) async {
    final body = {'user': user, 'message': 'ok', 'access_token': 'token'};
    await holding[name]?.future;
    return _json(body);
  }
}
