# Talivo Admin Web

React + TypeScript admin dashboard for analytics, learning stats, user metrics, and moderation/report workflows.

## Prerequisites

- Node.js 20+
- npm 10+
- Running Talivo API (`api/`) or Railway API access
- Admin user account (`is_admin = true`)

## Setup

```bash
cd admin-web
npm install
```

Create `.env` (or `.env.local`) when needed:

```bash
# Required in production-like environments where API key middleware is enabled
VITE_API_CLIENT_KEY=<same value as API_CLIENT_SECRET>

# Optional:
# In dev, empty means same-origin + Vite proxy (recommended)
# Set only if you want direct local API calls without proxy
VITE_API_BASE_URL=http://localhost:8000
```

## Run

```bash
npm run dev
```

- In development, requests default to same-origin paths so Vite can proxy `/api` and `/assets`.
- For local API development, set `VITE_API_BASE_URL=http://localhost:8000`.

## Build and lint

```bash
npm run lint
npm run build
npm run preview
```

## Deploy on Railway

The admin UI is built into the combined nginx image in `deploy/railway-web/`
alongside the marketing site.

### Railway service setup

1. **Service** in the project -> same repo, root directory **repo root (`/`)**
2. **Config file path:** `deploy/railway-web/railway.toml` (uses Dockerfile build)
3. **Variable (required at build time):**
   - `VITE_API_CLIENT_KEY` — same string as API `API_CLIENT_SECRET`
4. **Optional:** `VITE_API_BASE_URL` — omit to use the default production API in `src/lib/config.ts` (`https://archipelago-production.up.railway.app`)
5. Attach `admin.talivo.org` to the same combined web service.

### CORS (required after first deploy)

The hosted admin UI calls the API from a different origin. On the **`api`**
service, include the canonical web/admin origins in `CORS_ORIGINS`
(comma-separated), then redeploy API:

```text
https://talivo.org,https://admin.talivo.org
```

Without this, login and API calls fail with browser CORS errors.

### Local Docker smoke test

```bash
docker build -f deploy/railway-web/Dockerfile \
  --build-arg VITE_API_CLIENT_KEY=your-key \
  --build-arg VITE_API_BASE_URL=https://archipelago-production.up.railway.app \
  --build-arg PUBLIC_API_BASE_URL=https://archipelago-production.up.railway.app \
  -t talivo-web .
docker run -p 8080:8080 -e PORT=8080 talivo-web
```

Open `http://localhost:8080`.

## Authentication and permissions

- Login uses `POST /api/v1/auth/login`.
- Only accounts with `is_admin=true` can access dashboard tabs.
- Session token is stored in `sessionStorage`.

## API contract wrappers

Typed wrappers are in:

- `src/lib/contracts/authContract.ts`
- `src/lib/contracts/adminAnalyticsContract.ts`

Use these wrappers instead of ad-hoc fetch calls when adding new admin endpoint integrations.

## Troubleshooting

- `403 Forbidden` on login:
  - Confirm `VITE_API_CLIENT_KEY` matches API `API_CLIENT_SECRET`.
  - Confirm your account has `is_admin=true`.
- Network/CORS errors in browser:
  - Prefer `npm run dev` with default proxy behavior.
  - If calling API directly from localhost, ensure API `CORS_ORIGINS` includes your origin.
- Empty screenshot/assets:
  - Ensure API static assets are reachable and admin is pointing to the expected API base URL.
