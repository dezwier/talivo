import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:archipelago/src/core/api/api_client.dart';

/// Answers the API requests of a test file and keeps them. The app has one [ApiClient], made on
/// first use: create this before anything else touches it (at the top of `main`).
class MockApi {
  MockApi() {
    http.runWithClient(ApiClient.new, () => MockClient(_answer));
  }

  final List<http.Request> requests = [];

  /// No connection: every request fails.
  bool offline = false;

  /// A connection on which requests hang: none answers before this completes.
  Completer<void>? hanging;

  /// The cards every `POST /dictionary` answers with.
  List<Map<String, dynamic>> dictionaryItems = [];

  /// `POST /dictionary` answers with the page asked for, and says whether more follow.
  bool pagesDictionary = false;

  /// What `POST /dictionary` fails with; null: it answers.
  int? dictionaryStatus;

  /// The card a lesson asked for by its id is about, with its one exercise; null: no lesson.
  Map<String, dynamic>? lessonConcept;

  /// The decks every deck list request answers with.
  List<Map<String, dynamic>> decks = [];

  /// What `GET /concepts/{id}/card-setup-status` says of the setup; null: the route is not mocked.
  bool? setupComplete;

  /// The user a change of the languages answers with, with the pair sent; null: the route is not
  /// mocked.
  Map<String, dynamic>? account;

  /// The languages `GET /languages` answers with.
  List<Map<String, dynamic>> languages = [];

  /// The kind suggestions `GET /concepts/kind-suggestions` answers with.
  List<Map<String, dynamic>> kindSuggestions = [];

  /// What `POST .../move-kind` answers, but for its `kind`; null: the route is not mocked.
  Map<String, dynamic>? movePlan;

  /// The card `GET /concepts/{id}` answers with, without lemmas; null: the route is not mocked.
  Map<String, dynamic>? concept;

  /// The JSON bodies of the `POST` requests to a path ending in [path], oldest first.
  List<Map<String, dynamic>> bodiesTo(String path) => [
        for (final request in requests)
          if (request.method == 'POST' && request.url.path.endsWith(path))
            jsonDecode(request.body) as Map<String, dynamic>,
      ];

  /// The `concept_id` of each lesson asked for one card, oldest first.
  List<int> get singleCardLessons => [
        for (final request in requests)
          if (request.url.path.endsWith('/lessons/generate'))
            if ((jsonDecode(request.body) as Map<String, dynamic>)['concept_id'] case final int id) id,
      ];

  /// Added to what every bins request answers with.
  Map<String, dynamic> bins = {};

  /// The `filter_config` of each card list request, oldest first; not of those for the whole list
  /// kept on the device (100 cards a page), which has no filter.
  List<Map<String, dynamic>> get listFilters => [
        for (final body in bodiesTo('/dictionary'))
          if (body['page_size'] != 100) body['filter_config'] as Map<String, dynamic>,
      ];

  /// The `filter_config` of each request to a path ending in [path], oldest first.
  List<Map<String, dynamic>> filtersTo(String path) => [
        for (final request in requests)
          if (request.url.path.endsWith(path))
            (jsonDecode(request.body) as Map<String, dynamic>)['filter_config'] as Map<String, dynamic>,
      ];

  /// Whether `POST /concept-image/upload/{id}` succeeds.
  bool takesImages = false;

  void reset() {
    requests.clear();
    takesImages = false;
    offline = false;
    hanging = null;
    dictionaryItems = [];
    pagesDictionary = false;
    dictionaryStatus = null;
    lessonConcept = null;
    account = null;
    decks = [];
    languages = [];
    kindSuggestions = [];
    setupComplete = null;
    movePlan = null;
    concept = null;
    bins = {};
  }

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    await hanging?.future;
    if (offline) throw http.ClientException('offline');
    final path = request.url.path;
    final Object? body;
    if (path.contains('/concept-image/upload/') && takesImages) {
      body = {'image_url': '/assets/4.webp'};
    } else if (path.endsWith('/concepts/generate-only')) {
      body = {
        'concept': {'id': 99},
      };
    } else if (request.method == 'POST' && path.endsWith('/topics')) {
      final sent = jsonDecode(request.body) as Map<String, dynamic>;
      body = {'id': 50, 'name': sent['name'], 'created_by_user_id': sent['user_id'], 'word_type': sent['word_type']};
    } else if (path.endsWith('/move-kind') && movePlan != null) {
      body = {'kind': (jsonDecode(request.body) as Map<String, dynamic>)['kind'], ...movePlan!};
    } else if (request.method == 'PUT' && RegExp(r'/topics/\d+$').hasMatch(path)) {
      body = {
        ...decks.firstWhere((deck) => path.endsWith('/${deck['id']}')),
        ...jsonDecode(request.body) as Map<String, dynamic>,
      };
    } else if (request.method == 'PUT' && RegExp(r'/concepts/\d+$').hasMatch(path)) {
      body = concept ?? <String, dynamic>{};
    } else if (request.method == 'DELETE' && RegExp(r'/concepts/\d+$').hasMatch(path)) {
      body = <String, dynamic>{};
    } else if (request.method == 'GET' && RegExp(r'/concepts/\d+$').hasMatch(path) && concept != null) {
      body = concept;
    } else if (path.contains('/lemmas/concept/') && concept != null) {
      body = <Object>[];
    } else if (path.endsWith('/card-setup-status') && setupComplete != null) {
      body = {'setup_complete': setupComplete, 'setup_succeeded': false};
    } else if (path.endsWith('/concepts/kind-suggestions')) {
      body = kindSuggestions;
    } else if (path.endsWith('/concepts/kind-suggestions/answer')) {
      body = {'moved': 0};
    } else if (path.endsWith('/dictionary')) {
      if (dictionaryStatus case final status?) return http.Response('{"detail": "broken"}', status);
      final sent = jsonDecode(request.body) as Map<String, dynamic>;
      final page = pagesDictionary ? sent['page'] as int : 1;
      final size = pagesDictionary ? sent['page_size'] as int : 20;
      body = {
        'items': pagesDictionary ? dictionaryItems.skip((page - 1) * size).take(size).toList() : dictionaryItems,
        'total': dictionaryItems.length,
        'page': page,
        'page_size': size,
        'has_next': pagesDictionary && page * size < dictionaryItems.length,
        'has_previous': false,
      };
    } else if (path.endsWith('/concepts/count/total')) {
      body = {'count': dictionaryItems.length};
    } else if (path.endsWith('/dictionary/facet-counts')) {
      body = {'total_concepts_without_topic': 3};
    } else if (path.endsWith('/lessons/generate')) {
      final asked = (jsonDecode(request.body) as Map<String, dynamic>)['concept_id'];
      body = {
        'concepts': [if (asked != null && lessonConcept != null) lessonConcept],
        'native_language': 'en',
        'filtered_concepts_count': 0,
      };
    } else if (path.endsWith('/lessons/generate-exercises') && lessonConcept != null) {
      body = {
        'exercises': [
          {'id': 'ex-1', 'type': 'discovery', 'concept': lessonConcept},
        ],
      };
    } else if (path.endsWith('/leitner-distribution')) {
      body = {'language_code': 'it', 'distribution': <Object>[], 'new_concepts_count': 4, ...bins};
    } else if (path.endsWith('/scripts')) {
      body = {'scripts': <Object>[]};
    } else if (path.endsWith('/auth/update-languages') && account != null) {
      account = {...account!, ...jsonDecode(request.body) as Map<String, dynamic>};
      body = {'user': account, 'message': 'ok'};
    } else if (path.endsWith('/languages')) {
      body = {'languages': languages};
    } else if (path.contains('/users/leaderboard/')) {
      body = {'entries': <Object>[], 'total': 0};
    } else if (path.endsWith('/topics') || path.endsWith('/topics/your-islands')) {
      body = {'topics': decks, 'total': decks.length};
    } else {
      return http.Response('{"detail": "not mocked"}', 404, headers: {'content-type': 'application/json'});
    }
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
  }
}
