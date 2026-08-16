import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:archipelago/src/core/api/api_client.dart';
import 'package:archipelago/src/features/shared/data/token_storage.dart';
import 'package:archipelago/firebase_options.dart';

/// FCM push notification: register device token with backend when user is logged in.
/// Android and iOS are treated the same (token registered, backend sends to all tokens).
/// Web is skipped so only in-app notifications are used there.
/// iOS push delivery also requires APNs key in Firebase (Apple Developer).
class PushNotificationService {
  static bool _initialized = false;
  static final Map<String, Future<void>> _inFlightByToken = {};

  static Future<void> init() async {
    if (_initialized) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }
      if (!kIsWeb && Platform.isIOS) {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      FirebaseMessaging.instance.onTokenRefresh.listen((String token) {
        registerTokenWithBackend(token);
      });
      _initialized = true;
    } catch (_) {
      // Firebase not configured; push will be no-op
    }
  }

  static Future<void> registerTokenIfLoggedIn() async {
    if (kIsWeb) return;
    final hasToken = await TokenStorage.hasToken();
    if (!hasToken) return;
    try {
      if (!_initialized) await init();
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken != null && fcmToken.isNotEmpty) {
        await registerTokenWithBackend(fcmToken);
      }
    } catch (_) {
      // FCM not available or not configured
    }
  }

  static String _getPlatform() {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    return 'android';
  }

  static Future<void> registerTokenWithBackend(String fcmToken) async {
    final existing = _inFlightByToken[fcmToken];
    if (existing != null) return existing;
    final task = () async {
      try {
        await ApiClient().post(
          '/auth/device-token',
          body: {'token': fcmToken, 'platform': _getPlatform()},
        );
      } catch (_) {
        // Backend may be unreachable or auth expired; ignore
      } finally {
        _inFlightByToken.remove(fcmToken);
      }
    }();
    _inFlightByToken[fcmToken] = task;
    return task;
  }
}
