// File generated from existing configs (google-services.json, GoogleService-Info.plist).
// Regenerate with: flutterfire configure (after adding $HOME/.pub-cache/bin to PATH).

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  /// Talivo runs on iOS and Android only.
  static FirebaseOptions get currentPlatform => switch (defaultTargetPlatform) {
        TargetPlatform.iOS => ios,
        _ => android,
      };

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAVlJSUZAwp8i0qRwDuOlgIeh3hLvlxKpc',
    appId: '1:713082101815:android:e3e6283ee91cd856505fb2',
    messagingSenderId: '713082101815',
    projectId: 'talivo-367f8',
    storageBucket: 'talivo-367f8.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAy7OoYSQ8ihtGNzoxBJQNzTTGzNCbmeyA',
    appId: '1:713082101815:ios:8b84f5d414d30b7f505fb2',
    messagingSenderId: '713082101815',
    projectId: 'talivo-367f8',
    storageBucket: 'talivo-367f8.firebasestorage.app',
  );
}
