# Web build and deployment

After `flutter build web`, output is in `build/web`. For the app to work with client-side routes (e.g. `/privacy`), your host must serve `index.html` for those paths.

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

### Railway (Docker + nginx)

This app’s Docker image already serves the Flutter web build with nginx and **SPA routing is already configured**: `nginx.conf` has `try_files $uri $uri/ /index.html;`, so `/privacy` and other client routes return `index.html` and the app router works. No extra config needed.

**Custom domain (e.g. Namecheap):**

1. In **Railway**: open your service → **Settings** → **Networking** → **Public Networking** → **Generate Domain** (or use the default `*.railway.app`). Copy the generated URL (e.g. `your-app.up.railway.app`).
2. In **Namecheap**: go to **Domain List** → **Manage** for your domain → **Advanced DNS**.
   - To use the **root** domain (e.g. `yourdomain.com`): add an **A Record** with Host `@`, Value = Railway’s IP (Railway may show it in the custom domain setup), or use a **URL Redirect** to your Railway URL.
   - To use a **subdomain** (e.g. `app.yourdomain.com`): add a **CNAME Record** with Host `app` (or whatever subdomain), Value = your Railway hostname (e.g. `your-app.up.railway.app`).
3. In **Railway**: **Settings** → **Networking** → **Custom Domain** → add `app.yourdomain.com` (or your domain). Railway will then serve the app on that domain.

After DNS propagates, `https://app.yourdomain.com/privacy` will work.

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
