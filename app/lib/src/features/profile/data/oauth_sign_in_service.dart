import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'dart:convert';

import 'package:archipelago/src/features/profile/data/oauth_platform_stub.dart'
    if (dart.library.io) 'oauth_platform_io.dart' as oauth_platform;

/// Result of Google Sign-In: id_token and access_token (for Firebase Auth).
class GoogleSignInResult {
  final String idToken;
  final String? accessToken;
  GoogleSignInResult({required this.idToken, this.accessToken});
}

/// Result of Apple Sign-In: id_token, rawNonce (for Firebase), authorization code (for Firebase OAuth exchange), and optionally email/name (only on first sign-in)
class AppleSignInResult {
  final String idToken;
  final String rawNonce;
  /// Apple authorization code; pass to Firebase as OAuth [accessToken] with idToken + rawNonce.
  final String authorizationCode;
  final String? email;
  final String? fullName;
  AppleSignInResult({
    required this.idToken,
    required this.rawNonce,
    required this.authorizationCode,
    this.email,
    this.fullName,
  });
}

/// Web (and iOS) server client ID for Google Sign-In.
/// Set via --dart-define=GOOGLE_WEB_CLIENT_ID=xxx; match the meta tag in web/index.html for web.
const String _kGoogleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue: '',
);

/// Wraps native Google and Apple sign-in. Returns id_token for backend verification.
class OAuthSignInService {
  static bool _lastGoogleSignInWasCancelled = false;

  /// Read-and-reset flag that indicates whether the previous Google attempt was explicitly cancelled by the user.
  static bool consumeLastGoogleSignInWasCancelled() {
    final value = _lastGoogleSignInWasCancelled;
    _lastGoogleSignInWasCancelled = false;
    return value;
  }

  static void _markGoogleSignInCancelled() {
    _lastGoogleSignInWasCancelled = true;
  }

  /// Whether [error] from Google Sign-In indicates the user dismissed the flow.
  @visibleForTesting
  static bool isGoogleSignInUserCancellation(Object? error) {
    if (error is! PlatformException) return false;
    final code = error.code.toLowerCase();
    final message = (error.message ?? '').toLowerCase();
    if (code == GoogleSignIn.kSignInCanceledError) return true;
    if (code.contains('cancel') || message.contains('cancel')) return true;
    // Android SIGN_IN_CANCELLED (12501) is sometimes surfaced only in the message.
    if (code.contains('12501') || message.contains('12501')) return true;
    // Some Android builds return sign_in_failed with a generic message when the user backs out.
    if (code == 'sign_in_failed' && message.contains('signin failed')) {
      return true;
    }
    return false;
  }

  static String _sha256Hex(String input) {
    final bytes = utf8.encode(input);
    final digest = sha256.convert(bytes);
    final b = digest.bytes;
    final sb = StringBuffer();
    for (final v in b) {
      sb.write(v.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  /// Use Web client ID as serverClientId so Google returns id_token (recommended for Android and iOS).
  static String get _effectiveServerClientId {
    if (kIsWeb) return '';
    return _kGoogleWebClientId;
  }

  static final bool _hasServerClientId = !kIsWeb && _effectiveServerClientId.isNotEmpty;
  static final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: const ['email', 'openid'],
    // Web: OAuth 2.0 Web client ID for browser flow.
    clientId: kIsWeb && _kGoogleWebClientId.isNotEmpty
        ? _kGoogleWebClientId
        : null,
    // Android/iOS: Web client ID so id_token is returned for Firebase/backend.
    serverClientId: _hasServerClientId ? _effectiveServerClientId : null,
  );

  /// For debugging: whether GOOGLE_WEB_CLIENT_ID was passed at build time (run via ./run from app/).
  static bool get hasServerClientId => _hasServerClientId;

  /// Exposed for web-only GIS flow (renderButton + authenticationEvents). Do not use on mobile.
  static GoogleSignIn get googleSignInForWeb => _googleSignIn;

  /// Web client ID for plugin init (from dart-define or meta tag). Null = plugin uses meta tag.
  static String? get webClientIdForPlugin =>
      _kGoogleWebClientId.isNotEmpty ? _kGoogleWebClientId : null;

  /// Trigger Google Sign-In and return id_token. Returns null if cancelled or error.
  /// When [forceAccountPicker] is true, clears the current Google account first so
  /// the user is shown the account picker (e.g. after "Google account not linked").
  /// On web, prefer the GIS flow (renderButton + setPendingWebGoogleSignIn) instead of calling this.
  static Future<GoogleSignInResult?> signInWithGoogle({bool forceAccountPicker = false}) async {
    _lastGoogleSignInWasCancelled = false;
    if (kIsWeb) {
      // Web: signIn() is deprecated and blocked by COOP; use renderButton + authenticationEvents.
      return null;
    }
    try {
      if (forceAccountPicker) {
        try {
          await _googleSignIn.signOut();
          await _googleSignIn.disconnect();
        } catch (_) {
          // Ignore: "Failed to disconnect" etc. when no prior account; still proceed to signIn().
        }
      }
      final account = await _googleSignIn.signIn();
      if (account == null) {
        _markGoogleSignInCancelled();
        return null;
      }
      final GoogleSignInAuthentication auth;
      try {
        auth = await account.authentication;
      } catch (e) {
        if (isGoogleSignInUserCancellation(e)) {
          _markGoogleSignInCancelled();
        }
        return null;
      }
      final idToken = auth.idToken;
      if (idToken == null || idToken.isEmpty) return null;
      return GoogleSignInResult(idToken: idToken, accessToken: auth.accessToken);
    } catch (e, st) {
      if (isGoogleSignInUserCancellation(e)) {
        _markGoogleSignInCancelled();
        return null;
      }
      if (kDebugMode) {
        // ignore: avoid_print
        print('Google sign-in error: $e');
        // ignore: avoid_print
        print(st);
      }
      return null;
    }
  }

  /// Trigger Sign in with Apple and return id_token, rawNonce (for Firebase), and optionally email/name.
  /// Returns null if cancelled or not available (e.g. Android without support).
  static Future<AppleSignInResult?> signInWithApple() async {
    try {
      final rawNonce = generateNonce();
      final hashedNonce = _sha256Hex(rawNonce);
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: hashedNonce,
      );
      final idToken = credential.identityToken;
      if (idToken == null || idToken.isEmpty) return null;
      final fullName = credential.givenName != null || credential.familyName != null
          ? '${credential.givenName ?? ''} ${credential.familyName ?? ''}'.trim()
          : null;
      return AppleSignInResult(
        idToken: idToken,
        rawNonce: rawNonce,
        authorizationCode: credential.authorizationCode,
        email: credential.email,
        fullName: fullName?.isEmpty == true ? null : fullName,
      );
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    } catch (_) {
      rethrow;
    }
  }

  /// Whether Sign in with Apple is available (iOS 13+, macOS 10.15+)
  static Future<bool> get isAppleSignInAvailable async {
    if (!oauth_platform.isAppleSignInAvailablePlatform) return false;
    return SignInWithApple.isAvailable();
  }
}
