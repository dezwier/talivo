import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/core/api/api_client_error_handling.dart';

void main() {
  group('parseApiErrorResponse', () {
    test('parses detail.message from JSON', () {
      final r = http.Response(
        '{"detail":{"message":"nope"}}',
        400,
      );
      expect(parseApiErrorResponse(r), 'nope');
    });

    test('falls back on non-JSON body', () {
      final r = http.Response('plain', 500);
      expect(parseApiErrorResponse(r), contains('500'));
    });
  });
}
