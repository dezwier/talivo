# Firebase Auth setup (after migration)

This guide covers steps 2, 3, and 4 to get Firebase Auth working end-to-end.

---

## Step 2: Firebase Console and API (backend) credentials

### 2.1 Enable auth providers in Firebase Console

1. Open [Firebase Console](https://console.firebase.google.com/) and select your project (or create one).
2. Go to **Build → Authentication**.
3. Click **Get started** if you haven’t used Auth yet.
4. Open the **Sign-in method** tab and enable:
   - **Email/Password** – turn on “Email/Password” (and “Email link” only if you want link-based login).
   - **Google** – turn on, choose a support email, and note the **Web SDK configuration** (Web client ID). For iOS/Android you’ll add client IDs from the Apple/Google configs below.
   - **Apple** – turn on; you’ll need an Apple Developer account and a Services ID. Configure the Services ID and key as described in the in-console instructions (App ID, Services ID, key ID, team ID, client ID, key file).

### 2.2 Service account for the API (Firebase Admin SDK)

The API verifies Firebase ID tokens and (for the migration script) creates users. It needs a **service account**.

1. In Firebase Console go to **Project settings** (gear) → **Service accounts**.
2. Click **Generate new private key** for the Firebase Admin SDK. Save the JSON file somewhere safe (e.g. `api/config/firebase-service-account.json` – and add that path to `.gitignore`).
3. Set the environment variable for the API process:
   - **Local:**  
     `export GOOGLE_APPLICATION_CREDENTIALS=/absolute/path/to/firebase-service-account.json`  
     (or add to your `api/.env` if you load it there.)
   - **Production (e.g. Railway):** Add `GOOGLE_APPLICATION_CREDENTIALS` with the path where you store the file, or use another supported option (e.g. env vars for key content if your stack supports it).

Without this, `verify_firebase_id_token()` and the migration script will fail with “Firebase is not configured”.

### 2.3 OAuth client IDs (Google) for your app

- **Web:** In Firebase Console → Authentication → Sign-in method → Google → Web SDK configuration, copy the **Web client ID**. Use it in the Flutter web build (e.g. `--dart-define=GOOGLE_WEB_CLIENT_ID=...` or the meta tag in `web/index.html`).
- **iOS/Android:** Create OAuth 2.0 client IDs in [Google Cloud Console](https://console.cloud.google.com/apis/credentials) (iOS and Android application types), then add their client IDs in Firebase → Authentication → Google (or keep using them in your backend’s `GOOGLE_OAUTH_CLIENT_IDS` for any legacy flows). The Flutter app uses Firebase for Google sign-in, so Firebase must know these clients if you use them there.

---

## Step 3: App (Flutter) Firebase config

Firebase Auth in the app needs the **same project** as in step 2. The app uses `Firebase.initializeApp()` and then `FirebaseAuth.instance`.

### 3.1 Get config files from Firebase

1. Firebase Console → **Project settings** (gear) → **Your apps**.
2. If you don’t have an app yet, add one (iOS, Android, or Web).
3. For each platform you ship:
   - **iOS:** Download `GoogleService-Info.plist` and replace (or add) it under `app/ios/Runner/GoogleService-Info.plist`.
   - **Android:** Download `google-services.json` and place it under `app/android/app/google-services.json`.
   - **Web:** Copy the `firebaseConfig` object (apiKey, authDomain, projectId, etc.) and use it in your web init (e.g. in `index.html` or in Dart with `Firebase.initializeApp(options: ...)`).

You already have `GoogleService-Info.plist` and `google-services.json` in the repo (used for FCM). Ensure they are for the **same** Firebase project where you enabled Auth and the service account.

### 3.2 Initialize Firebase before Auth

The app calls `Firebase.initializeApp()` in `AuthService._ensureFirebaseInit()` the first time you use login/register/Forgot password. That runs automatically when the user hits Sign in or Sign up. No change in `main.dart` is required unless you want to init earlier (e.g. for splash or analytics).

- If the config files are missing or invalid, `Firebase.initializeApp()` can throw; the app catches it and returns a friendly error (e.g. “Could not get sign-in token” or “Firebase is not configured”).
- For **web**, ensure the same `firebaseConfig` is used when initializing the app (e.g. from `index.html` script or from a Dart config).

### 3.3 Optional: run without Firebase (e.g. dev)

If you run the app without valid Firebase config (e.g. no `GoogleService-Info.plist` or wrong project), auth flows will fail at `Firebase.initializeApp()` or at sign-in. To test the rest of the app without signing in, you can keep using a stub or skip opening the auth screen.

---

## Step 4: Optional bulk migration of existing users

This step is only needed if you have **existing users** in your database (from before Firebase) and you want them to be able to sign in with Firebase without using the legacy login first.

### 4.1 What the script does

- Finds all `User` rows where `firebase_uid` is `NULL` and `email` is not a placeholder (e.g. not `*@placeholder.local`).
- For each such user:
  - Creates a Firebase user with that **email** and a **random temporary password** (they don’t get the password).
  - Sets `User.firebase_uid` to the new Firebase UID and adds a `UserAuthIdentity` row with `provider='firebase'`.
- If a Firebase user with that email already exists (e.g. they signed up on the app after the migration), it **links** that existing Firebase UID to the app user instead of creating a new one.

After the script, those users **must use “Forgot password?”** in the app to set a new password and then sign in with email/password.

### 4.2 Prerequisites

- Migration **078** applied (`alembic upgrade head` already run).
- `GOOGLE_APPLICATION_CREDENTIALS` set so the script can use the Firebase Admin SDK (same as step 2.2).
- Database URL and env (e.g. `DATABASE_URL`) so the script can connect (same as your API).

### 4.3 Run the script

From the **api** directory:

```bash
# Dry run: only prints what would be done, no DB or Firebase changes
python scripts/migrate_users_to_firebase.py --dry-run

# Actual run: creates Firebase users and sets firebase_uid
python scripts/migrate_users_to_firebase.py
```

If the script fails for a user (e.g. invalid email or Firebase quota), it logs the error and continues with the next user; the transaction for that user is rolled back.

### 4.4 Alternative: lazy migration only

If you don’t run the script, existing users can still sign in with the **legacy** email/password endpoint (`POST /auth/login`). On that first successful login, the backend will:

- Create (or link) a Firebase user with the same email and password.
- Set `user.firebase_uid` and add the `firebase` identity.

After that, they can use the **new** app flow (Firebase email/password sign-in and “Forgot password?”). So step 4 is optional if you’re okay with existing users doing one legacy login first.
