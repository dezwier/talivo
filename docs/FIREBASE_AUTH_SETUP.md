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

- **Web:** Create a **Web application** OAuth client in [Google Cloud Console](https://console.cloud.google.com/apis/credentials) (same project as Firebase). Add **Authorized JavaScript origins** (e.g. `http://localhost:PORT`, `https://yourdomain.com`). Put the client ID in `app/web/index.html` in the `<meta name="google-signin-client_id" content="...">` tag. See `app/web/README.md`.
- **iOS:** When you add an iOS app in Firebase and download `GoogleService-Info.plist`, Firebase creates an iOS OAuth client in GCP. Use the **CLIENT_ID** and **REVERSED_CLIENT_ID** from that plist in `app/ios/Runner/Info.plist` (GIDClientID and CFBundleURLSchemes). No need to create an iOS client manually in GCP unless you use a different flow.
- **Android:** Create an **Android** OAuth client in [Google Cloud Console](https://console.cloud.google.com/apis/credentials) (same project as Firebase):
  1. **APIs & Services** → **Credentials** → **Create credentials** → **OAuth client ID**.
  2. Application type: **Android**.
  3. Name: e.g. `Talivo Android`.
  4. **Package name:** `ai.learnfromdata.talivo` (must match your app).
  5. **SHA-1 certificate fingerprint:** use the same SHA-1 you added in Firebase (e.g. from Play Console → App integrity → App signing key certificate, or from your upload keystore: `keytool -list -v -keystore your.keystore`). Format: `AA:BB:CC:...` (colons).
  6. Create. Then in Firebase → Project settings → Your apps → Android app, you can re-download `google-services.json` so it includes this client (or Firebase may already have linked it if you added the SHA-1 there first).
  - **Use SHA-1, not SHA-256:** For Google Sign-In, Firebase and the Android OAuth client in GCP use **SHA-1** certificate fingerprints. Add SHA-1 in Firebase (Play Console shows both SHA-1 and SHA-256 under App signing key; use the SHA-1). You can add SHA-256 as well, but do not remove the SHA-1.
  - **Android emulator / debug:** If you run without `app/android/key.properties` (or with a different keystore), the app is signed with the **debug** keystore and its SHA-1 is different. Add the debug SHA-1 in Firebase (Project settings → Your apps → Android → Add fingerprint), create a second **Android** OAuth client in GCP with the same package and the **debug** SHA-1, then re-download `google-services.json`. Debug SHA-1: `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android`.
  - **Android: "Google sign-in failed" or no token:** Some setups need the **Web** client ID as `GOOGLE_WEB_CLIENT_ID` (in `app/.env`) so the Android app gets an id_token. Try `GOOGLE_WEB_CLIENT_ID=713082101815-m6ojt1oebbbn5mqiefm1b1umg7atio62.apps.googleusercontent.com` (your Web client from GCP). If that fixes Android but breaks iOS, use the iOS client in `.env` when building for iOS and the Web client when building for Android, or keep one and accept the trade-off.

### 2.4 API: GOOGLE_OAUTH_CLIENT_IDS (fix “wrong audience” when linking Google)

The API verifies Google ID tokens when you **link** Google or sign in with Google. The token’s **audience** (`aud`) must match one of the client IDs configured on the API.

- In the API’s environment (e.g. `api/.env` or Railway), set **GOOGLE_OAUTH_CLIENT_IDS** to a comma-separated list of OAuth client IDs that the app can send:
  - **Web:** the same Web client ID as in `app/web/index.html` (`<meta name="google-signin-client_id" content="...">`).
  - **Android / iOS:** if the app uses `GOOGLE_WEB_CLIENT_ID` as `serverClientId`, the token audience is usually the **Web** client ID, so that one is enough. If you don’t use `serverClientId`, add the Android and/or iOS client IDs as well.
- Example: `GOOGLE_OAUTH_CLIENT_IDS=123456789-xxx.apps.googleusercontent.com,987654321-yyy.apps.googleusercontent.com`
- If you get **“Invalid Google ID token: wrong audience”** when linking or signing in with Google, add the missing client ID (the one your app is using) to `GOOGLE_OAUTH_CLIENT_IDS`.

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

### 3.3 Linked accounts (Account settings)

For users who sign in with Firebase (`firebase_uid` set), the **Account settings → Link** section shows the providers that are actually linked on Firebase (password, Google, Apple). The API reads them from Firebase when you open linked accounts (`GET /auth/linked-accounts`). On each Firebase login we also sync the sign-in method into the app DB so legacy paths stay consistent. Link/unlink in the app still update the app DB; the list shown comes from Firebase when the user has `firebase_uid`.

### 3.4 Optional: run without Firebase (e.g. dev)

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
