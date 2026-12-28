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

  /// The cards every `POST /dictionary` answers with.
  List<Map<String, dynamic>> dictionaryItems = [];

  /// The `filter_config` of each card list request, oldest first.
  List<Map<String, dynamic>> get listFilters => [
        for (final request in requests)
          if (request.method == 'POST' && request.url.path.endsWith('/dictionary'))
            (jsonDecode(request.body) as Map<String, dynamic>)['filter_config'] as Map<String, dynamic>,
      ];

  /// The `filter_config` of each request to a path ending in [path], oldest first.
  List<Map<String, dynamic>> filtersTo(String path) => [
        for (final request in requests)
          if (request.url.path.endsWith(path))
            (jsonDecode(request.body) as Map<String, dynamic>)['filter_config'] as Map<String, dynamic>,
      ];

  void reset() {
    requests.clear();
    dictionaryItems = [];
  }

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    final Object? body;
    if (path.endsWith('/dictionary')) {
      body = {
        'items': dictionaryItems,
        'total': dictionaryItems.length,
        'page': 1,
        'page_size': 20,
        'has_next': false,
        'has_previous': false,
      };
    } else if (path.endsWith('/concepts/count/total')) {
      body = {'count': dictionaryItems.length};
    } else if (path.endsWith('/dictionary/facet-counts')) {
      body = {'total_concepts_without_topic': 3};
    } else if (path.endsWith('/lessons/generate')) {
      body = {'concepts': <Object>[], 'native_language': 'en', 'filtered_concepts_count': 0};
    } else if (path.endsWith('/leitner-distribution')) {
      body = {'language_code': 'it', 'distribution': <Object>[], 'new_concepts_count': 4};
    } else if (path.endsWith('/scripts')) {
      body = {'scripts': <Object>[]};
    } else if (path.endsWith('/languages')) {
      body = {'languages': <Object>[]};
    } else if (path.endsWith('/topics') || path.endsWith('/topics/your-islands')) {
      body = {'topics': <Object>[], 'total': 0};
    } else {
      return http.Response('{"detail": "not mocked"}', 404, headers: {'content-type': 'application/json'});
    }
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
  }
}
