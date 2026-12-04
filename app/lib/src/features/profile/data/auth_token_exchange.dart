// No dart:io: avoid web load issues; we only check error strings (e.g. 'SocketException').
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

/// Turns a Firebase ID token into a Talivo session (`POST /auth/firebase`).
///
/// Sign-in itself (email, Google, Apple) is done by `AccountController`
/// from the shared lfd_account package.
class AuthTokenExchange {
  /// Stores the app JWT and returns the user. Throws [ApiException] on failure.
  static Future<User> exchangeFirebaseToken(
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
    if (accessToken == null || accessToken.isEmpty) {
      throw ApiException('Sign-in did not return a session. Try again.');
    }
    await TokenStorage.saveToken(accessToken);
    return User.fromJson(envelope.user);
  }
}
