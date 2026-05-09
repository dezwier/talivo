import 'package:firebase_auth/firebase_auth.dart' hide User;
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/profile/data/auth_token_exchange.dart';

/// Google + Apple sign-in flows and provider linking/unlinking.
class AuthOAuthActions {
  /// Google: sign in to Firebase with Google credential, then exchange for app JWT.
  /// [googleIdToken] and [googleAccessToken] from OAuthSignInService.signInWithGoogle().
  static Future<Map<String, dynamic>> loginWithGoogle(
    String googleIdToken,
    String? googleAccessToken, {
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    try {
      await AuthTokenExchange.ensureFirebaseInit();
      final credential = GoogleAuthProvider.credential(
        idToken: googleIdToken,
        accessToken: googleAccessToken,
      );
      final cred = await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await cred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'success': false, 'message': 'Could not get sign-in token.'};
      }
      return AuthTokenExchange.exchangeFirebaseToken(
        idToken,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
      );
    } on FirebaseAuthException catch (e) {
      String msg = e.message ?? e.code;
      if (e.code == 'account-exists-with-different-credential') {
        msg = 'This email is already used with another sign-in method. Try signing in with email or another provider.';
      } else if (e.code == 'invalid-credential' || e.code == 'operation-not-allowed') {
        msg = 'Google sign-in is not set up correctly. Check that this app\'s SHA-1 is added in Firebase Console (Authentication → Sign-in method → Google).';
      }
      return {'success': false, 'message': msg};
    } on ApiException catch (e) {
      final code = e.originalError is Map<String, dynamic>
          ? (e.originalError as Map<String, dynamic>)['code'] as String?
          : null;
      return {'success': false, 'message': e.message, 'code': code};
    } catch (e) {
      return {'success': false, 'message': 'Google sign-in failed. Try again or use email sign-in.'};
    }
  }

  /// Apple: sign in to Firebase with Apple credential, then exchange for app JWT.
  /// [appleIdToken] and [appleRawNonce] from Apple sign-in (nonce must be the one used in the Apple request).
  /// [appleAuthorizationCode] from Apple (pass as Firebase OAuth accessToken) so Firebase can complete the Apple exchange.
  static Future<Map<String, dynamic>> loginWithApple({
    required String appleIdToken,
    required String appleRawNonce,
    String? appleAuthorizationCode,
    String? nativeLanguage,
    String? learningLanguage,
    bool loginOnly = false,
  }) async {
    try {
      await AuthTokenExchange.ensureFirebaseInit();
      final credential = OAuthProvider('apple.com').credential(
        idToken: appleIdToken,
        rawNonce: appleRawNonce,
        accessToken: appleAuthorizationCode,
      );
      final cred = await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await cred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'success': false, 'message': 'Could not get sign-in token.'};
      }
      return AuthTokenExchange.exchangeFirebaseToken(
        idToken,
        nativeLanguage: nativeLanguage,
        learningLanguage: learningLanguage,
      );
    } on FirebaseAuthException catch (e) {
      final msg = e.message ?? e.code;
      final lower = msg.toLowerCase();
      if (lower.contains('invalid oauth response') && lower.contains('apple.com')) {
        return {
          'success': false,
          'code': e.code,
          'message': 'Apple sign-in is enabled, but Firebase cannot complete the Apple OAuth exchange.\n\n'
              'Check in Firebase Console → Authentication → Sign-in method → Apple:\n'
              '• Services ID matches the Apple Services ID you created\n'
              '• OAuth code flow configuration has Team ID, Key ID, and the .p8 private key\n'
              'And in Apple Developer → your Services ID:\n'
              '• Domain is exactly talivo-367f8.firebaseapp.com\n'
              '• Return URL is exactly https://talivo-367f8.firebaseapp.com/__/auth/handler\n\n'
              'Firebase error code: ${e.code}\n'
              'Firebase message: $msg',
        };
      }
      return {'success': false, 'code': e.code, 'message': msg};
    } on ApiException catch (e) {
      final code = e.originalError is Map<String, dynamic>
          ? (e.originalError as Map<String, dynamic>)['code'] as String?
          : null;
      return {'success': false, 'message': e.message, 'code': code};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> getLinkedAccounts() async {
    try {
      final data = await ApiClient().get('/auth/linked-accounts') as Map<String, dynamic>;
      final list = data['providers'] as List<dynamic>?;
      return {
        'success': true,
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message, 'providers': <String>[]};
    } catch (e) {
      return {'success': false, 'message': e.toString(), 'providers': <String>[]};
    }
  }

  /// Link Google to the current user. Uses Firebase token when possible (same as login; no Google audience config needed).
  /// Always calls the API so backend can clear unlinked_firebase_providers and return the real providers list.
  static Future<Map<String, dynamic>> linkGoogle(String idToken, [String? accessToken]) async {
    try {
      await AuthTokenExchange.ensureFirebaseInit();
      final user = FirebaseAuth.instance.currentUser;
      Map<String, dynamic> body;
      if (user != null) {
        // Link credential to current Firebase user, then send Firebase token (avoids wrong-audience on API).
        try {
          final credential = GoogleAuthProvider.credential(
            idToken: idToken,
            accessToken: accessToken ?? '',
          );
          await user.linkWithCredential(credential);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'credential-already-in-use') {
            return {'success': false, 'message': 'This Google account is already linked to another user.'};
          }
          if (e.code == 'provider-already-linked') {
            // Google is already linked on Firebase; still call API so backend clears unlinked and returns full providers list.
          } else {
            rethrow;
          }
        }
        final firebaseToken = await user.getIdToken(true);
        if (firebaseToken != null && firebaseToken.isNotEmpty) {
          body = {'firebase_id_token': firebaseToken};
        } else {
          body = {'id_token': idToken};
        }
      } else {
        body = {'id_token': idToken};
      }
      final data = await ApiClient().post(
        '/auth/link/google',
        body: body,
      ) as Map<String, dynamic>;
      final list = data['providers'] as List<dynamic>?;
      return {
        'success': true,
        'message': data['message'] as String? ?? 'Google account linked',
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Link Apple to the current user. When signed in with Firebase, links Apple on Firebase first (like Google),
  /// then sends [firebase_id_token] so GET /linked-accounts matches Firebase.
  static Future<Map<String, dynamic>> linkApple({
    required String idToken,
    required String rawNonce,
    required String authorizationCode,
    String? email,
    String? fullName,
  }) async {
    try {
      await AuthTokenExchange.ensureFirebaseInit();
      final user = FirebaseAuth.instance.currentUser;
      final body = <String, dynamic>{};
      if (user != null) {
        try {
          final credential = OAuthProvider('apple.com').credential(
            idToken: idToken,
            rawNonce: rawNonce,
            accessToken: authorizationCode,
          );
          await user.linkWithCredential(credential);
        } on FirebaseAuthException catch (e) {
          if (e.code == 'credential-already-in-use') {
            return {'success': false, 'message': 'This Apple account is already linked to another user.'};
          }
          if (e.code == 'provider-already-linked') {
            // Apple already linked on Firebase; still call API to sync DB and providers list.
          } else {
            rethrow;
          }
        }
        final firebaseToken = await user.getIdToken(true);
        if (firebaseToken != null && firebaseToken.isNotEmpty) {
          body['firebase_id_token'] = firebaseToken;
        } else {
          body['id_token'] = idToken;
        }
      } else {
        body['id_token'] = idToken;
      }
      if (email != null) body['email'] = email;
      if (fullName != null) body['full_name'] = fullName;
      final data = await ApiClient().post(
        '/auth/link/apple',
        body: body,
      ) as Map<String, dynamic>;
      final list = data['providers'] as List<dynamic>?;
      return {
        'success': true,
        'message': data['message'] as String? ?? 'Apple account linked',
        'providers': list?.cast<String>() ?? <String>[],
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Firebase provider IDs for unlinking (client-side only; API cannot unlink on Firebase).
  static const Map<String, String> _firebaseProviderIds = {
    'google': 'google.com',
    'apple': 'apple.com',
  };

  static Future<Map<String, dynamic>> unlinkProvider(String provider) async {
    try {
      final data = await ApiClient().delete('/auth/link/$provider') as Map<String, dynamic>?;
      var list = data?['providers'] as List<dynamic>?;
      list ??= [];

      // Actually unlink on Firebase so the provider is removed there too (API only updates app DB).
      final firebaseProviderId = _firebaseProviderIds[provider];
      if (firebaseProviderId != null) {
        await AuthTokenExchange.ensureFirebaseInit();
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          try {
            await user.unlink(firebaseProviderId);
            // Refetch so returned list matches Firebase (provider now removed).
            final linked = await getLinkedAccounts();
            if (linked['success'] == true && linked['providers'] != null) {
              list = List<dynamic>.from(linked['providers'] as List<String>);
            }
          } on FirebaseAuthException catch (_) {
            // Continue with API result; Firebase unlink is best-effort (e.g. provider already removed).
          }
        }
      }

      return {
        'success': true,
        'message': data?['message'] as String? ?? 'Provider unlinked',
        'providers': (list ?? <dynamic>[]).cast<String>(),
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }
}
