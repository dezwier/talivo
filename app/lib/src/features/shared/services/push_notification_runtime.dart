import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:archipelago/firebase_options.dart';

/// Background handler for FCM messages.
/// Must be a top-level function and marked entry-point so it works when the app is terminated.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (_) {
    // If Firebase can't initialize (misconfigured), don't crash background isolate.
  }
}

class PushNotificationRuntime {
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;
    if (kIsWeb) {
      _initialized = true;
      return;
    }

    // Ensure Firebase is ready (main() already does this, but background entry points may not).
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    }

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    await _requestRuntimeNotificationPermissionIfNeeded();
    await _configureIosForegroundPresentation();

    _initialized = true;
  }

  static Future<void> _requestRuntimeNotificationPermissionIfNeeded() async {
    // iOS permission request is handled elsewhere (and can also be triggered by FirebaseMessaging.requestPermission).
    // For Android 13+, POST_NOTIFICATIONS is runtime permission; request it explicitly.
    if (Platform.isAndroid) {
      try {
        await Permission.notification.request();
      } catch (_) {
        // If permission_handler isn't available in some build, fail silently.
      }
    }
  }

  /// Suppress system banners/sounds when FCM delivers while the app is in the foreground.
  static Future<void> _configureIosForegroundPresentation() async {
    if (!Platform.isIOS) return;
    try {
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );
    } catch (_) {}
  }
}
