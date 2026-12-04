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

Copy `.env.example` to `.env` and fill in `API_CLIENT_KEY` and `ADMIN_GATEWAY_KEY` (Railway API variables `API_CLIENT_SECRET` and `ADMIN_GATEWAY_KEY`).

## Run

```bash
npm run dev
```

The admin has no login of its own. The Vite dev proxy forwards `/api` and `/assets` to `VITE_API_PROXY_TARGET` (default: Railway production) and adds `X-API-Key` and `X-Admin-Gateway-Key`, as the gateway's nginx does in production. The keys stay on the dev server, never in the bundle. The API then acts as `ADMIN_GATEWAY_USER_EMAIL`.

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

nginx adds `X-API-Key` and `X-Admin-Gateway-Key` on the way to the API, which then acts as `ADMIN_GATEWAY_USER_EMAIL` (an `is_admin` user); see `api/app/core/security.py`.

Local `npm run dev` keeps `base: /`.

### CORS

Behind the gateway the admin calls the API from the same origin (through nginx), so it needs no CORS entry. `CORS_ORIGINS` on the API only matters for a standalone admin on another origin.

## Authentication and permissions

- No login screen and no token: every call is signed by the proxy in front (gateway nginx, or Vite in dev).
- The gateway user (`ADMIN_GATEWAY_USER_EMAIL`) must have `is_admin=true`.

## API contract wrappers

Typed wrappers are in:

- `src/lib/contracts/adminAnalyticsContract.ts`

Use these wrappers instead of ad-hoc fetch calls when adding new admin endpoint integrations.

## Troubleshooting

- `403` (invalid API key) or `401` in dev: check `API_CLIENT_KEY` and `ADMIN_GATEWAY_KEY` in `.env`, then restart `npm run dev`.
- Empty screenshot/assets:
  - Ensure API static assets are reachable and admin is pointing to the expected API base URL.
