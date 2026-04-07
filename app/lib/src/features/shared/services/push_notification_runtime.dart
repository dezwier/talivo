import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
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
  static final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();

  static const String _androidChannelId = 'talivo_push_default';
  static const String _androidChannelName = 'Notifications';
  static const String _androidChannelDescription =
      'General notifications (cards due, reminders, trophies, card ready).';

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

    await _initLocalNotifications();
    await _requestRuntimeNotificationPermissionIfNeeded();
    await _configureIosForegroundPresentation();
    _wireForegroundListener();

    _initialized = true;
  }

  static Future<void> _initLocalNotifications() async {
    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    const initSettings =
        InitializationSettings(android: androidSettings, iOS: iosSettings);

    await _local.initialize(initSettings);

    // Create a default notification channel for Android 8+.
    final androidPlugin =
        _local.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          _androidChannelId,
          _androidChannelName,
          description: _androidChannelDescription,
          importance: Importance.high,
        ),
      );
    }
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

  static Future<void> _configureIosForegroundPresentation() async {
    if (!Platform.isIOS) return;
    try {
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {}
  }

  static void _wireForegroundListener() {
    FirebaseMessaging.onMessage.listen((RemoteMessage msg) async {
      // When the app is in the foreground, iOS/Android typically won't show a system notification
      // unless we display one ourselves.
      final n = msg.notification;
      final title = n?.title ?? msg.data['title']?.toString() ?? 'Talivo';
      final body = n?.body ?? msg.data['body']?.toString() ?? '';
      if (body.trim().isEmpty) return;

      try {
        await _local.show(
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
          title,
          body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              _androidChannelId,
              _androidChannelName,
              channelDescription: _androidChannelDescription,
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
            ),
          ),
        );
      } catch (_) {
        // Ignore any local notification failures; push open handling still works.
      }
    });
  }
}

