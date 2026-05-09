import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/data/api_response_cache.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';

/// Encapsulates session-expired snackbar suppression and token/cache clearing
/// concerns so [AuthProvider] can focus on user state + [ChangeNotifier]
/// orchestration. All methods are safe to call from any thread.
class AuthSessionPolicy {
  DateTime? _suppressSessionExpiredSnackUntil;

  /// True while we should suppress "Session expired" snackbars (e.g. just after
  /// account deletion when 401s are expected).
  bool get shouldSuppressSessionExpiredSnack =>
      _suppressSessionExpiredSnackUntil != null &&
      DateTime.now().isBefore(_suppressSessionExpiredSnackUntil!);

  /// Clear the suppression window. Called whenever a fresh user session is
  /// persisted (login/register/refresh).
  void clearSuppression() {
    _suppressSessionExpiredSnackUntil = null;
  }

  /// Drop the JWT and start suppressing "Session expired" UI for [duration].
  /// Use immediately after the server confirms account deletion so in-flight
  /// requests stop using a token the server no longer accepts.
  Future<void> beginAccountDeletionWindow({
    Duration duration = const Duration(seconds: 8),
  }) async {
    await TokenStorage.clearToken();
    _suppressSessionExpiredSnackUntil = DateTime.now().add(duration);
    ApiClient.beginSuppressSessionExpired();
  }

  /// Re-enable normal session-expired UI after the deletion window completes.
  void endAccountDeletionWindow() {
    ApiClient.endSuppressSessionExpired();
  }

  /// Clear cached API responses for [userId] (or anonymous when null). Used by
  /// logout so the next sign-in does not see another user's cached data.
  Future<void> clearResponseCacheForUser(int? userId) async {
    await ApiResponseCache.instance.clearForUser(userId);
  }
}
