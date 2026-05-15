import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:archipelago/src/features/profile/data/oauth_sign_in_service.dart';

void main() {
  group('OAuthSignInService.isGoogleSignInUserCancellation', () {
    test('recognizes sign_in_canceled', () {
      expect(
        OAuthSignInService.isGoogleSignInUserCancellation(
          PlatformException(code: GoogleSignIn.kSignInCanceledError),
        ),
        isTrue,
      );
    });

    test('recognizes Android dismiss with sign_in_failed', () {
      expect(
        OAuthSignInService.isGoogleSignInUserCancellation(
          PlatformException(
            code: 'sign_in_failed',
            message: 'Signin failed',
          ),
        ),
        isTrue,
      );
    });

    test('ignores unrelated sign_in_failed messages', () {
      expect(
        OAuthSignInService.isGoogleSignInUserCancellation(
          PlatformException(
            code: 'sign_in_failed',
            message: 'com.google.android.gms.common.api.ApiException: 10:',
          ),
        ),
        isFalse,
      );
    });

    test('ignores non-platform errors', () {
      expect(
        OAuthSignInService.isGoogleSignInUserCancellation(StateError('x')),
        isFalse,
      );
    });
  });
}
