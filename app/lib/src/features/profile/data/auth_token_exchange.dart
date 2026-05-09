// No dart:io: avoid web load issues; we only check error strings (e.g. 'SocketException').
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart' hide User;
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/core/api/contracts/auth_contracts.dart';
import 'package:archipelago/src/core/api/network_error_message.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Internal helper shared by sibling auth files; format a connectivity error.
String authConnectivityMessage(NetworkException e) {
  return formatNetworkConnectivityMessage(
    e,
    baseUrl: ApiConfig.baseUrl,
    fallback: e.message,
    includePhysicalDeviceHint: true,
  );
}

/// Firebase initialization + JWT exchange + email/password auth.
class AuthTokenExchange {
  /// Ensure Firebase is initialized (required for auth). Initialization happens in main.dart with options.
  static Future<void> ensureFirebaseInit() async {
    if (Firebase.apps.isEmpty) {
      throw StateError(
        'Firebase not initialized. Ensure Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform) is called in main().',
      );
    }
  }

  /// Exchange Firebase ID token for app JWT and user; store token.
  static Future<Map<String, dynamic>> exchangeFirebaseToken(
    String idToken, {
    String? nativeLanguage,
    String? learningLanguage,
  }) async {
    final request = FirebaseTokenExchangeRequest(
      idToken: idToken,
      nativeLanguage: nativeLanguage,
      learningLanguage: learningLanguage,
    );
    final data = await ApiClient().post(
      '/auth/firebase',
      body: request.toJson(),
      skipAuth: true,
    ) as Map<String, dynamic>;
    final envelope = AuthApiEnvelope.fromJson(data);
    final accessToken = envelope.accessToken;
    if (accessToken != null) {
      await TokenStorage.saveToken(accessToken);
    }
    return {
      'success': true,
      'user': User.fromJson(envelope.user),
      'message': envelope.message,
      'access_token': accessToken,
    };
  }

  /// Login with email and password (Firebase Auth, then exchange for app JWT).
  static Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      await ensureFirebaseInit();
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final idToken = await cred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'success': false, 'message': 'Could not get sign-in token.'};
      }
      return exchangeFirebaseToken(idToken);
    } on FirebaseAuthException catch (e) {
      String msg = e.message ?? e.code;
      if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
        msg = 'Invalid email or password. If you are an existing user, use Forgot password to set a new password.';
      } else if (e.code == 'invalid-email') {
        msg = 'Invalid email address.';
      }
      return {'success': false, 'message': msg};
    } on NetworkException catch (e) {
      final errorMessage = authConnectivityMessage(e);
      return {'success': false, 'message': errorMessage};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  /// Send password reset email (Firebase only).
  static Future<Map<String, dynamic>> sendPasswordResetEmail(String email) async {
    try {
      await ensureFirebaseInit();
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
      return {'success': true, 'message': 'Check your email for a reset link.'};
    } on FirebaseAuthException catch (e) {
      String msg = e.message ?? e.code;
      if (e.code == 'user-not-found') {
        msg = 'No account found with this email.';
      } else if (e.code == 'invalid-email') {
        msg = 'Invalid email address.';
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      return {'success': false, 'message': 'Could not send reset email: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> register(
    String username,
    String email,
    String password,
  ) async {
    try {
      await ensureFirebaseInit();
      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      if (username.trim().isNotEmpty && cred.user != null) {
        await cred.user!.updateDisplayName(username.trim());
      }
      final idToken = await cred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'success': false, 'message': 'Could not get sign-in token.'};
      }
      return exchangeFirebaseToken(idToken);
    } on FirebaseAuthException catch (e) {
      String msg = e.message ?? e.code;
      if (e.code == 'email-already-in-use') {
        msg = 'This email is already registered. Sign in or use another email.';
      } else if (e.code == 'invalid-email') {
        msg = 'Invalid email address.';
      } else if (e.code == 'weak-password') {
        msg = 'Password is too weak. Use at least 6 characters.';
      }
      return {'success': false, 'message': msg};
    } on NetworkException catch (e) {
      final errorMessage = authConnectivityMessage(e);
      return {'success': false, 'message': errorMessage};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }
}
