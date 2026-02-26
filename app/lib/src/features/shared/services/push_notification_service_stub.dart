/// Stub: no Firebase. Use when GoogleService-Info.plist / google-services.json
/// are missing or invalid so the app does not crash.
/// Build with --dart-define=FIREBASE_PUSH=true and valid config to enable push.
class PushNotificationService {
  static Future<void> init() async {}
  static Future<void> registerTokenIfLoggedIn() async {}
}
