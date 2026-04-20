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
