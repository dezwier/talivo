# Web build and deployment

After `flutter build web`, output is in `build/web`. For the app to work with client-side routes (e.g. `/privacy`), your host must serve `index.html` for those paths.

## Firebase Auth (Google Sign-In) for web

Firebase’s copy-paste snippet uses `<script type="module">` and `import`; Flutter needs the **compat** SDK and a global `firebase.initializeApp()`, so we don’t paste that snippet as-is.

1. **`app/web/index.html`** already has the compat scripts and a `firebaseConfig` block. If you add a new Web app in Firebase, copy only the **firebaseConfig** values from the snippet into that block.
2. **Create a Web OAuth client in GCP** (if you don’t have one):
   - Open [Google Cloud Console](https://console.cloud.google.com) and select the **same project** as your Firebase app (e.g. talivo-367f8).
   - Go to **APIs & Services** → **Credentials**.
   - Click **Create credentials** → **OAuth client ID**.
   - If asked, complete the **OAuth consent screen** (e.g. User type: External, add app name and support email).
   - Application type: **Web application**.
   - Name: e.g. `Talivo Web`.
   - Under **Authorized JavaScript origins** click **Add URI** and add:
     - `http://localhost:PORT` (for local dev; use the port from `flutter run -d chrome`, e.g. `http://localhost:54321`).
     - Your production URL, e.g. `https://yourdomain.com`.
   - Click **Create**, then copy the **Client ID** (e.g. `713082101815-xxxxx.apps.googleusercontent.com`).
3. **`app/web/index.html`**: set the meta tag to that Client ID:  
   `<meta name="google-signin-client_id" content="YOUR_CLIENT_ID">`  
   Replace `PASTE_WEB_CLIENT_ID_HERE` (or the current value) with the Client ID you copied.

## 1. Configure the host so `/privacy` works

The app uses client-side routing (go_router). Any path (e.g. `/`, `/privacy`) must return the same `index.html` so Flutter loads and the router can show the right screen.

### Firebase Hosting

In project root (or where you run `firebase deploy`), create or edit `firebase.json`:

```json
{
  "hosting": {
    "public": "app/build/web",
    "ignore": ["firebase.json", "**/.*", "**/node_modules/**"],
    "rewrites": [
      { "source": "**", "destination": "/index.html" }
    ]
  }
}
```

Deploy: `firebase deploy`.

### Netlify

Option A — Redirects in UI: **Site settings → Build & deploy → Redirects** → add rule: from `/*`, to `/index.html`, status **200**.

Option B — File: put a `_redirects` file in the folder that gets published (e.g. `build/web`). So in `app/web/_redirects` add:

```
/*    /index.html   200
```

Then in Netlify set build command to e.g. `flutter build web && cp web/_redirects build/web/` and publish directory to `build/web`.

### Vercel

In `app/` add `vercel.json`:

```json
{
  "rewrites": [{ "source": "/(.*)", "destination": "/index.html" }]
}
```

Set the build output directory to `build/web` in the Vercel project settings.

### Other hosts (nginx, Apache, etc.)

- **nginx**: `try_files $uri $uri/ /index.html;`
- **Apache**: Enable `mod_rewrite` and a rule that sends all requests to `index.html` (same idea as above).

---

## 2. Set the real privacy contact email

Edit the constants at the top of:

**`lib/src/features/legal/presentation/privacy_policy_screen.dart`**

- `kPrivacyContactEmail` — set to your real address (e.g. `privacy@yourdomain.com`).
- `kPrivacyPolicyLastUpdated` — set to the date you last changed the policy text (e.g. `'March 15, 2025'`).

Rebuild web after changing them.
