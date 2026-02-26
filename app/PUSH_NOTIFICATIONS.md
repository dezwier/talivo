# Push notifications (FCM)

## Current setup

- The app **already uses** the Firebase push implementation (`push_notification_service_firebase.dart`).
- When you’re logged in, the app registers your device token with the backend.
- The backend sends FCM pushes when cards are ready (if you have “Card creation” enabled in settings).

## To get push when the app is closed or in background

1. **Run the API migration** (so the backend can store card-ready in-app notifications and you see them when you open the app):
   ```bash
   cd api && alembic upgrade head
   ```
   Use your normal environment (e.g. load `.env` or set `SECRET_KEY` and `CORS_ORIGINS`).

2. **iOS: keep a valid `GoogleService-Info.plist`**
   - Path: `app/ios/Runner/GoogleService-Info.plist`
   - It must be the file from [Firebase Console](https://console.firebase.google.com/) for the iOS app with bundle ID **`ai.learnfromdata.talivo`**.
   - Your current plist already has `GOOGLE_APP_ID` and the correct `BUNDLE_ID`. If you ever get a crash about invalid `GOOGLE_APP_ID`, download a fresh plist from Firebase and replace this file.

3. **Backend**
   - The API must have Firebase Admin credentials (e.g. `GOOGLE_APPLICATION_CREDENTIALS` or default credentials) so it can send FCM messages.

4. **In the app**
   - Log in at least once so the device token is sent to the backend.
   - In Settings → Push notification, leave **Card creation** checked if you want “card ready” push.

## If you had to disable Firebase (stub)

If you previously switched to the stub because of crashes, you can switch back to Firebase by changing the import in `lib/src/features/shared/providers/auth_provider.dart`:

- From: `import '.../push_notification_service_stub.dart' as push;`
- To:   `import '.../push_notification_service_firebase.dart' as push;`

Right now the app is already using the Firebase import.
