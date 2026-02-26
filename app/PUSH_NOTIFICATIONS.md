# Push notifications (FCM)

## Android and iOS: same behavior

- **In-app:** Always (cards made/edited/generated, 10+ cards due). Stored in `user_notification`; shown in the bell.
- **Push (app closed or in background):** Only when the relevant setting is on (Card creation, Cards due, Daily reminder). The app registers the device token on both Android and iOS; the backend sends to all stored tokens. No platform-specific logic.

**iOS push delivery** requires an Apple Developer account and an APNs key uploaded in [Firebase Console](https://console.firebase.google.com/) (Project settings → Cloud Messaging → Apple app configuration). Until that is done, in-app notifications work on iOS as on Android; push will start being delivered once APNs is configured.

**Web:** Push is disabled (the app does not register a token on web). Only in-app notifications are used.

## Current setup

- The app uses the Firebase push implementation (`push_notification_service_firebase.dart`).
- When you’re logged in (on Android or iOS), the app registers your device token with the backend. Web does not register.
- The backend sends FCM pushes when: cards are ready / 10+ cards due / daily reminder (if the user has the corresponding setting enabled).

## To get push when the app is closed or in background

1. **Run the API migration** (so the backend can store in-app notifications):
   ```bash
   cd api && alembic upgrade head
   ```
   Use your normal environment (e.g. load `.env` or set `SECRET_KEY` and `CORS_ORIGINS`).

2. **Android:** Keep a valid `google-services.json` in `app/android/app/` (from Firebase Console for bundle ID `ai.learnfromdata.talivo`).

3. **iOS: keep a valid `GoogleService-Info.plist`**
   - Path: `app/ios/Runner/GoogleService-Info.plist`
   - From [Firebase Console](https://console.firebase.google.com/) for the iOS app with bundle ID **`ai.learnfromdata.talivo`**.
   - For push to be delivered on device: add an APNs key (Apple Developer account) in Firebase → Project settings → Cloud Messaging → Apple app configuration.

4. **Backend**
   - The API must have Firebase Admin credentials (e.g. `GOOGLE_APPLICATION_CREDENTIALS` or default credentials) so it can send FCM messages.

5. **In the app**
   - Log in at least once so the device token is sent to the backend (Android/iOS only).
   - In Settings → Push notification, enable the options you want (Card creation, Cards due, Daily reminder).

## If you had to disable Firebase (stub)

If you previously switched to the stub because of crashes, you can switch back to Firebase by changing the import in `lib/src/features/shared/providers/auth_provider.dart`:

- From: `import '.../push_notification_service_stub.dart' as push;`
- To:   `import '.../push_notification_service_firebase.dart' as push;`

Right now the app is already using the Firebase import.
