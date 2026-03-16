// File generated from existing configs (web/index.html, google-services.json, GoogleService-Info.plist).
// Regenerate with: flutterfire configure (after adding $HOME/.pub-cache/bin to PATH).

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return web;
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCNDorn2y1t2CIP7ovlb7z4ul1Qsmy7WTc',
    appId: '1:713082101815:web:44ede46b1c2d1e75505fb2',
    messagingSenderId: '713082101815',
    projectId: 'talivo-367f8',
    authDomain: 'talivo-367f8.firebaseapp.com',
    storageBucket: 'talivo-367f8.firebasestorage.app',
    measurementId: 'G-MKP4K6YESD',
  );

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
