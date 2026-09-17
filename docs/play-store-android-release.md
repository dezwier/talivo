# Google Play Store: Android release (Talivo)

Guide to building and publishing the Talivo Android app to the Google Play Store. Company: **learnfromdata.ai**, product: **Talivo**, application ID: **`ai.learnfromdata.talivo`**.

## Prerequisites

- [Google Play Developer account](https://play.google.com/console) ($25 one-time).
- No physical Android device required: use the **Android emulator** (Android Studio AVD) and/or **Internal testing** track for testing.

---

## 1. Application ID

The app uses:

- **Application ID**: `ai.learnfromdata.talivo`
- **Namespace**: `ai.learnfromdata.talivo`

Configured in `app/android/app/build.gradle.kts`. Do not change the application ID after publishing (it would be a new app on Play).

---

## 2. Release signing (upload key)

Play requires a signed **Android App Bundle (AAB)**. Use an **upload keystore** and keep the file and passwords safe (back them up). Play App Signing will hold the final app signing key; you only manage the upload key.

### 2.1 Create the upload keystore (one-time)

From your machine (not in repo):

```bash
cd app/android
keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Use a strong password and fill in the prompts. Keep `upload-keystore.jks` in a safe place (e.g. `app/android/` locally, **never commit it**; it’s in `.gitignore`).

### 2.2 Configure Gradle with key.properties

The build needs your keystore password to sign the app. It reads that from a file called `key.properties`.

**Simple steps:**

1. **Create the file** (from repo root or from `app`):
   ```bash
   cd app/android
   cp key.properties.example key.properties
   ```

2. **Open** `app/android/key.properties` in a text editor. You’ll see:
   ```properties
   storePassword=your-store-password
   keyPassword=your-key-password
   keyAlias=upload
   storeFile=../upload-keystore.jks
   ```

3. **Replace** `your-store-password` and `your-key-password` with the password you chose when you created the keystore (usually the same for both). Leave `keyAlias` and `storeFile` as they are.

4. **Save.** Do not commit this file (it’s in `.gitignore`).

After this, `flutter build appbundle` will sign the release with your upload key.

---

## 3. API key for production backend

The app sends an API key to the backend. For release AABs you must bake it in before building.

**Recommended:** Put your keys in **`app/.env`** (do not commit; `.env` is gitignored). Add:

```properties
API_CLIENT_KEY=your-64-char-hex-key
GOOGLE_WEB_CLIENT_ID=your-web-client-id.apps.googleusercontent.com
```

Optional: add **`SENTRY_DSN`** (your Sentry Flutter project DSN) to enable crash reporting in Play Store builds. `./build_play` passes it to the build when set.

Then use `./build_play` (see section 5); it reads `.env` and passes the keys (and optional SENTRY_DSN) to the build.

---

## 4. Google Sign-In on Android

The app uses Google Sign-In. For Android you must register an **Android OAuth client** with the same application ID and the **SHA-1** of your keystore. Debug and release both use the same upload keystore, so one SHA-1 is enough.

### 4.1 Get SHA-1

You need the keystore file first (see section 2.1). Then run `keytool` and copy the **SHA-1** line from the output.

**Upload keystore (used for both debug and release):**

- From **app/android/**:  
  `keytool -list -v -keystore upload-keystore.jks -alias upload`
- From **app/**:  
  `keytool -list -v -keystore android/upload-keystore.jks -alias upload`
- From **repo root**:  
  `keytool -list -v -keystore app/android/upload-keystore.jks -alias upload`

It will ask for the keystore password (in `app/android/key.properties`). Copy the **SHA-1** from the output.

### 4.2 Create Android OAuth client (one client, one SHA-1)

Debug and release builds both use the same upload keystore (see `android/app/build.gradle.kts`), so you need **one** Android OAuth client with **one** SHA-1: the upload keystore’s.

1. Open [Google Cloud Console](https://console.cloud.google.com/) (same project as your iOS app, if applicable).
2. **APIs & Services → Credentials**.
3. **Create credentials → OAuth 2.0 Client ID** (or edit your existing Android client).
4. Application type: **Android**.
5. **Package name**: `ai.learnfromdata.talivo`.
6. **SHA-1 certificate fingerprint**: paste the upload keystore SHA-1 (section 4.1).
7. Create/Save. No `google-services.json` is required for Google Sign-In only; the OAuth client + SHA-1 is enough.

### 4.3 Pass Web client ID when running or building

The app needs your **OAuth 2.0 Web client ID** (same as for web) so it can get an `id_token` for the backend. Set it in **`app/.env`** (do not commit) as `GOOGLE_WEB_CLIENT_ID=...`. This is the single source of truth for keys; `./run` and `./build_play` read only from `app/.env`.

- **Run (debug):**  
  `./run -d <device_id>` — reads `app/.env` and passes keys to Flutter.
- **Build (release):**  
  Use `./build_play` (section 5); it reads `app/.env` and passes keys to the build.

Find the Web client ID in Google Cloud Console → APIs & Services → Credentials → your **Web application** OAuth 2.0 client.

---

## 5. Build the App Bundle

Put `API_CLIENT_KEY` and `GOOGLE_WEB_CLIENT_ID` in **`app/.env`** (do not commit). Then from the app directory:

```bash
cd app
./build_play
```

Output: `app/build/app/outputs/bundle/release/app-release.aab`. Upload this file in Play Console.

---

## 6. Play Console: first-time setup

1. **Create app**: [Play Console](https://play.google.com/console) → Add app → Fill in name (e.g. Talivo) and default language.
2. **Play App Signing**: When you upload the first AAB, accept **Play App Signing** so Google manages the app signing key. Use your upload key as the upload key; if asked, register your upload certificate (PEM) from Play Console.
3. **Release → Production** (or **Internal testing** first): Create a new release, upload `app-release.aab`, add release name, and save.

---

## 7. Store listing and policy (required)

Complete in Play Console:

- **Store listing**: Short description (≤80 chars), full description (≤4000 chars), app icon 512×512, feature graphic 1024×500, at least 2 phone screenshots.
- **Privacy policy**: Publish a policy at a public URL (what data you collect, how you use it, user rights). Add the URL in Play Console.
- **Data safety**: In **Policy → App content → Data safety**, declare data collected (e.g. account info, usage), whether it’s shared, and security practices (e.g. HTTPS).
- **Content rating**: Complete the questionnaire in **Policy → App content**.
- **Target audience**: Set age groups in **Policy → App content**.

### Delete account URL and Delete data URL

Google Play requires two separate URLs that users can use to request deletion:

- **Delete account URL**: A link where users can learn how to request that their **account and associated data** be deleted. The page must refer to your app/developer name (Talivo / Learn from Data), prominently show the steps to request account deletion, and specify what data is deleted or kept and any retention period.
- **Delete data URL**: A link where users can learn how to request that their **data** be deleted (account kept). Same requirements: app/developer name, steps, data types, retention.

Both pages are part of the Talivo web app and are linked from the in-app **About** drawer under **Data and account deletion**. Public URLs:

| Play Console field   | URL to use |
|---------------------|------------|
| **Privacy policy** | `https://learnfromdata.ai/talivo/docs#privacy` |
| **Delete account URL** | `https://learnfromdata.ai/talivo/docs#delete-account` |
| **Delete data URL** | `https://learnfromdata.ai/talivo/docs#delete-data` |
| **Website** (Store settings → Contact details, if set) | `https://learnfromdata.ai/talivo` |

App Store Connect: Privacy Policy URL `https://learnfromdata.ai/talivo/docs#privacy`, Support URL `https://learnfromdata.ai/talivo/feedback`, Marketing URL `https://learnfromdata.ai/talivo`.

Where to set them in Play Console: **Policy** → **App content** (or the equivalent section where Google shows the “Delete account URL” and “Delete data URL” fields). Each page explains steps (Profile → Settings → Delete account / Delete all data), what is deleted or kept, and retention (e.g. backups for a limited period as required by law or operations).

---

## 8. Testing without a physical Android device

- **Emulator**: Install Android Studio → Device Manager → Create Virtual Device (e.g. Pixel 6, API 34 with Play Store image). Run with:
  ```bash
  cd app && ./run -d <emulator_id>
  ```
  List devices: `flutter devices`.
- **Internal testing**: After uploading an AAB, add internal testers (e.g. your email). Install the app via the Play Store internal testing link on an emulator that has the Play Store, or on a borrowed device.

---

## Quick reference

| Step | Action |
|------|--------|
| App ID | `ai.learnfromdata.talivo` (already set in `build.gradle.kts`) |
| Signing | Create upload keystore, add `app/android/key.properties` from `key.properties.example` |
| API key / Google ID | Put in `app/.env` (do not commit): `API_CLIENT_KEY`, `GOOGLE_WEB_CLIENT_ID` |
| Google Sign-In | Add Android OAuth client with package `ai.learnfromdata.talivo` and upload keystore SHA-1 |
| Build | `cd app && ./build_play` (reads `app/.env`) |
| Upload | Play Console → Your app → Release → Upload AAB |
