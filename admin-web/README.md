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

Production admin is served at **`https://private.learnfromdata.ai/admin/talivo/`**, under the learnfromdata.ai top bar with a switcher over the studio's apps, behind that site's Sign in with Google (admins only). The site lives in the [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata) repo; its nginx reaches the `admin-web` Railway service (root `/admin-web`) over private networking. The old `learnfromdata.ai/talivo/admin/` redirects there.

That build runs in **gateway mode** (`src/lib/gateway.ts`), set by these Railway build variables on `admin-web`:

| Variable | Value |
| --- | --- |
| `VITE_ADMIN_GATEWAY` | `1`: no login screen, no token or API key in the bundle; follows the site's theme |
| `VITE_BASE_PATH` | `/admin/talivo/app/` |
| `VITE_API_BASE_URL` | `/admin/talivo` (same origin; nginx forwards `/admin/talivo/api/` and `/assets/` to the API) |
| `VITE_API_CLIENT_KEY` | unset |

nginx adds `X-API-Key` and `X-Admin-Gateway-Key` on the way to the API, which then acts as `ADMIN_GATEWAY_USER_EMAIL` (an `is_admin` user); see `api/app/core/security.py`. Without `VITE_ADMIN_GATEWAY`, the app keeps its own username/password login (local dev).

Local `npm run dev` keeps `base: /`.

Standalone `admin-web` Docker (root `/`) remains for local smoke tests.

### CORS

Behind the gateway the admin calls the API from the same origin (through nginx), so it needs no CORS entry. `CORS_ORIGINS` on the API only matters for a standalone admin on another origin.

### Local Docker smoke test

```bash
cd admin-web
docker build --build-arg VITE_API_CLIENT_KEY=your-key -t admin-web .
docker run -p 8080:8080 -e PORT=8080 admin-web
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
