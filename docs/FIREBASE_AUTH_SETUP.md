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

Linking, unlinking, password and email live in Firebase only, through the `lfd_account` package (learnfromdata `shared/account/SPEC.md`). The API keeps no provider list.

### 3.4 Optional: run without Firebase (e.g. dev)

If you run the app without valid Firebase config (e.g. no `GoogleService-Info.plist` or wrong project), auth flows will fail at `Firebase.initializeApp()` or at sign-in. To test the rest of the app without signing in, you can keep using a stub or skip opening the auth screen.

---

## Step 4: Import pre-Firebase password users

Users from before Firebase still have an unsalted SHA-256 hash in `user.password` and no `firebase_uid`. `scripts/import_firebase_users.py` imports them into Firebase with the same email and password (SHA256 import, one round), uid = user id, and stores the uid. Nothing is deleted.

From the **api** directory, with `DATABASE_URL` and `FIREBASE_SERVICE_ACCOUNT_JSON` of production:

```bash
python -m scripts.import_firebase_users          # dry run
python -m scripts.import_firebase_users --apply  # import
```

Imported emails are unverified: they sign in with their password first, then may link Google or Apple. A user whose email already belongs to another Firebase user is reported and skipped; that person signs in with Firebase and is adopted once the email is verified. After the import, a migration drops `user.password`.
