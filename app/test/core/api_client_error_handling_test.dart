import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:archipelago/src/core/api/api_client_error_handling.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';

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

  group('handleApiHttpError 401', () {
    test('passes failed access token to session-expired callback', () {
      String? seenToken;
      final r = http.Response('{"detail":"expired"}', 401);
      expect(
        () => handleApiHttpError(
          r,
          skipSessionExpiredOn401: false,
          onSessionExpired: (token) => seenToken = token,
          sessionExpiredSuppressCount: 0,
          failedAccessToken: 'old-jwt',
        ),
        throwsA(isA<AuthenticationException>()),
      );
      expect(seenToken, 'old-jwt');
    });

    test('skips session-expired callback when suppressed', () {
      var called = false;
      final r = http.Response('{"detail":"expired"}', 401);
      expect(
        () => handleApiHttpError(
          r,
          skipSessionExpiredOn401: false,
          onSessionExpired: (_) => called = true,
          sessionExpiredSuppressCount: 1,
          failedAccessToken: 'old-jwt',
        ),
        throwsA(isA<AuthenticationException>()),
      );
      expect(called, isFalse);
    });
  });
}
