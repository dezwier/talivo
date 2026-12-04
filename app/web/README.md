# Web build and deployment

After `flutter build web`, output is in `build/web`. For the app to work with client-side routes (e.g. `/privacy`), your host must serve `index.html` for those paths.

## Sign-in on web

Sign-in comes from the shared `lfd_account` package (see `learnfromdata/shared/account/SPEC.md`). On web, Google opens a Firebase popup, so no Google client id or meta tag is needed here. Add every domain the web app runs on under Firebase → Authentication → Settings → **Authorized domains**. Apple sign-in is iOS and macOS only.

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
