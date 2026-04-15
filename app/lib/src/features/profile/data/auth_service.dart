// No dart:io: avoid web load issues; we only check error strings (e.g. 'SocketException').
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart' hide User;
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

class AuthService {
  /// Ensure Firebase is initialized (required for auth). Initialization happens in main.dart with options.
  static Future<void> _ensureFirebaseInit() async {
    if (Firebase.apps.isEmpty) {
      throw StateError(
        'Firebase not initialized. Ensure Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform) is called in main().',
      );
    }
  }

  /// Exchange Firebase ID token for app JWT and user; store token.
  static Future<Map<String, dynamic>> _exchangeFirebaseToken(
    String idToken, {
    String? nativeLanguage,
    String? learningLanguage,
  }) async {
    final body = <String, dynamic>{'id_token': idToken};
    if (nativeLanguage != null && nativeLanguage.isNotEmpty) {
      body['native_language'] = nativeLanguage;
    }
    if (learningLanguage != null && learningLanguage.isNotEmpty) {
      body['learning_language'] = learningLanguage;
    }
    final data = await ApiClient().post(
      '/auth/firebase',
      body: body,
      skipAuth: true,
    ) as Map<String, dynamic>;
    final accessToken = data['access_token'] as String?;
    if (accessToken != null) {
      await TokenStorage.saveToken(accessToken);
    }
    return {
      'success': true,
      'user': User.fromJson(data['user'] as Map<String, dynamic>),
      'message': data['message'] as String? ?? 'Signed in.',
      'access_token': accessToken,
    };
  }

  /// Login with email and password (Firebase Auth, then exchange for app JWT).
  static Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      await _ensureFirebaseInit();
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final idToken = await cred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'success': false, 'message': 'Could not get sign-in token.'};
      }
      return _exchangeFirebaseToken(idToken);
    } on FirebaseAuthException catch (e) {
      String msg = e.message ?? e.code;
      if (e.code == 'user-not-found' || e.code == 'wrong-password' || e.code == 'invalid-credential') {
        msg = 'Invalid email or password. If you are an existing user, use Forgot password to set a new password.';
      } else if (e.code == 'invalid-email') {
        msg = 'Invalid email address.';
      }
      return {'success': false, 'message': msg};
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') ||
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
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
      await _ensureFirebaseInit();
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
      await _ensureFirebaseInit();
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
      return _exchangeFirebaseToken(idToken);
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
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') ||
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
      return {'success': false, 'message': errorMessage};
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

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
      await _ensureFirebaseInit();
      final credential = GoogleAuthProvider.credential(
        idToken: googleIdToken,
        accessToken: googleAccessToken,
      );
      final cred = await FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await cred.user?.getIdToken();
      if (idToken == null || idToken.isEmpty) {
        return {'success': false, 'message': 'Could not get sign-in token.'};
      }
      return _exchangeFirebaseToken(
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
      await _ensureFirebaseInit();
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
      return _exchangeFirebaseToken(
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
      await _ensureFirebaseInit();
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
      await _ensureFirebaseInit();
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
        await _ensureFirebaseInit();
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

  static Future<Map<String, dynamic>> updateUserLanguages(
    int userId,
    String? langNative,
    String? langLearning,
  ) async {
    try {
      final body = <String, dynamic>{};
      if (langNative != null) {
        body['lang_native'] = langNative;
      }
      if (langLearning != null) {
        body['lang_learning'] = langLearning;
      }

      final data = await ApiClient().patch('/auth/update-languages', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateLeitnerConfig(
    int userId,
    int? intervalStartHours,
  ) async {
    try {
      final body = <String, dynamic>{};
      if (intervalStartHours != null) {
        body['leitner_interval_start'] = intervalStartHours;
      }

      final data = await ApiClient().patch('/auth/update-leitner-config', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// [imageInput] can be a [File] (mobile/desktop) or ({List<int> bytes, String filename}) (e.g. web).
  static Future<Map<String, dynamic>> uploadUserProfileImage(
    dynamic imageInput,
  ) async {
    try {
      final data = await ApiClient().postMultipart(
        '/auth/upload-profile-image',
        files: {'file': imageInput},
      ) as Map<String, dynamic>;
      
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String? ?? 'Profile image uploaded successfully',
      };
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') || 
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateDailyGoal(
    int userId,
    int dailyGoal,
  ) async {
    try {
      final data = await ApiClient().patch(
        '/auth/update-daily-goal',
        body: {'daily_goal': dailyGoal},
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updateUserProfile({
    int? userId,
    String? username,
    String? email,
    String? password,
    String? currentPassword,
    String? fullName,
    String? timezone,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (username != null) {
        body['username'] = username;
      }
      if (email != null) {
        body['email'] = email;
      }
      if (password != null) {
        body['password'] = password;
      }
      if (currentPassword != null) {
        body['current_password'] = currentPassword;
      }
      if (fullName != null) {
        body['full_name'] = fullName;
      }
      if (timezone != null) {
        body['timezone'] = timezone;
      }

      final data = await ApiClient().patch('/auth/update-profile', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> updatePushPreferences({
    bool? pushCardCreationEnabled,
    bool? pushCardsDueEnabled,
    bool? pushDailyReminderEnabled,
    bool? pushTrophyEnabled,
    bool? pushSharingEnabled,
    bool? pushFriendRequestsEnabled,
    int? dailyReminderMinutes,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (pushCardCreationEnabled != null) body['push_card_creation_enabled'] = pushCardCreationEnabled;
      if (pushCardsDueEnabled != null) body['push_cards_due_enabled'] = pushCardsDueEnabled;
      if (pushDailyReminderEnabled != null) body['push_daily_reminder_enabled'] = pushDailyReminderEnabled;
      if (pushTrophyEnabled != null) body['push_trophy_enabled'] = pushTrophyEnabled;
      if (pushSharingEnabled != null) body['push_sharing_enabled'] = pushSharingEnabled;
      if (pushFriendRequestsEnabled != null) body['push_friend_requests_enabled'] = pushFriendRequestsEnabled;
      if (dailyReminderMinutes != null) body['daily_reminder_minutes'] = dailyReminderMinutes;
      final data = await ApiClient().patch('/auth/push-preferences', body: body) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String? ?? 'Push preferences updated',
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  /// Register a store subscription (e.g. after Google Play purchase). Returns updated user on success.
  static Future<Map<String, dynamic>> registerSubscription({
    required String store,
    required String purchaseToken,
    String productId = 'premium',
  }) async {
    try {
      final data = await ApiClient().post(
        '/auth/subscription',
        body: {
          'store': store,
          'purchase_token': purchaseToken,
          'product_id': productId,
        },
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'user': User.fromJson(data['user'] as Map<String, dynamic>),
        'message': data['message'] as String? ?? 'Subscription registered',
      };
    } on ApiException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': 'Network error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> checkUsernameAvailability(String username) async {
    try {
      final data = await ApiClient().get(
        '/auth/check-username',
        queryParameters: {'username': username},
      ) as Map<String, dynamic>;
      return {
        'success': true,
        'available': data['available'] as bool? ?? false,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'available': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'available': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  static Future<Map<String, dynamic>> deleteUserData(int userId) async {
    try {
      final data = await ApiClient().delete('/auth/delete-user-data') as Map<String, dynamic>?;
      if (data != null) {
        return {
          'success': true,
          'message': data['message'] as String? ?? 'User data deleted successfully',
          'exercises_deleted': data['exercises_deleted'] as int? ?? 0,
          'user_lemma_scripts_deleted':
              data['user_lemma_scripts_deleted'] as int? ??
              data['user_lemmas_deleted'] as int? ??
              0,
          'user_lemmas_deleted':
              data['user_lemma_scripts_deleted'] as int? ??
              data['user_lemmas_deleted'] as int? ??
              0,
          'lessons_deleted': data['lessons_deleted'] as int? ?? 0,
        };
      } else {
        return {
          'success': true,
          'message': 'User data deleted successfully',
          'exercises_deleted': 0,
          'user_lemma_scripts_deleted': 0,
          'user_lemmas_deleted': 0,
          'lessons_deleted': 0,
        };
      }
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') || 
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Delete all user data but keep the account. Returns success/error map.
  /// On success the server returns 204 (no body).
  static Future<Map<String, dynamic>> deleteAllDataKeepAccount() async {
    try {
      await ApiClient().delete('/auth/all-data');
      return {'success': true};
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') ||
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }

  /// Permanently delete the current user's account and all their data. Returns success/error map.
  /// On success the server returns 204 (no body).
  static Future<Map<String, dynamic>> deleteAccount() async {
    try {
      await ApiClient().delete('/auth/account');
      return {'success': true};
    } on NetworkException catch (e) {
      String errorMessage = e.message;
      final errorStr = e.toString();
      if (errorStr.contains('Connection refused') ||
          errorStr.contains('Failed host lookup') ||
          errorStr.contains('SocketException')) {
        final baseUrl = ApiConfig.baseUrl;
        errorMessage = 'Cannot connect to server at $baseUrl.\n\n'
            'Please ensure:\n'
            '• The API server is running\n'
            '• You are using the correct API URL for your platform\n'
            '• For physical devices, set hostIp in api_config.dart';
      }
      return {
        'success': false,
        'message': errorMessage,
      };
    } on ApiException catch (e) {
      return {
        'success': false,
        'message': e.message,
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'Network error: ${e.toString()}',
      };
    }
  }
}

