# Push notifications (FCM)

## Android and iOS: same behavior

- **In-app and push share one Settings toggle per type.** Turning off e.g. “Cards due for review” suppresses both the bell entry and the FCM push for that type. Daily reminder is push-only (no in-app row).
- **Push (app closed or in background):** Sent only when the matching setting is on. The app registers the device token on both Android and iOS; the backend sends to all stored tokens. No platform-specific logic.

**iOS push delivery** requires an Apple Developer account and an APNs key uploaded in [Firebase Console](https://console.firebase.google.com/) (Project settings → Cloud Messaging → Apple app configuration). Until that is done, in-app notifications work on iOS as on Android; push will start being delivered once APNs is configured.

**Web:** Push is disabled (the app does not register a token on web). Only in-app notifications are used (still gated by the same Settings toggles).

## Current setup

- The app uses the Firebase push implementation (`push_notification_service_firebase.dart`).
- When you’re logged in (on Android or iOS), the app registers your device token with the backend. Web does not register.
- The backend creates in-app rows and/or sends FCM pushes for: cards due, trophies, sharing, friend requests, daily reminder (push-only) — each only if the corresponding setting is enabled.
- Cards due carries `due_words_count` and `due_sentences_count` (text in the push data, numbers on the `GET /notifications` row): a tap opens Learn on Phrases when only phrases are due, else on Words.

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
   - In Settings → Notifications, enable the options you want (Cards due, Daily reminder, trophies, sharing, friend requests).

## Implementation

`lib/src/features/shared/providers/auth_provider.dart` imports the Firebase implementation directly via `push_notification_service_firebase.dart`. If Firebase needs to be temporarily disabled, reintroduce a no-op stub and switch the import in `auth_provider.dart`.

Preference mapping lives in `api/app/services/notification_service/preference.py` and is applied when creating notifications, listing `GET /notifications`, and computing push badge counts.
