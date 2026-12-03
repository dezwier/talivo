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

Production admin is served at **`https://learnfromdata.ai/talivo/admin`**. The `admin-web` Railway service (root `/admin-web`, built with `VITE_BASE_PATH=/talivo/admin/`) is reached over private networking from the learnfromdata.ai site, which lives in the [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata) repo. See [`docs/learnfromdata-web-deployment.md`](../docs/learnfromdata-web-deployment.md).

`VITE_BASE_PATH=/talivo/admin/` is set at image build time. Local `npm run dev` keeps `base: /`.

Standalone `admin-web` Docker (root `/`) remains for local smoke tests.

### CORS (required after first deploy)

The hosted admin UI calls the API from a different origin. On the **`api`** service, append the studio origin to `CORS_ORIGINS` (comma-separated), then redeploy API:

```text
https://learnfromdata.ai,https://www.learnfromdata.ai
```

Without this, login and API calls fail with browser CORS errors.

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
