# Talivo Marketing Website

Static Astro site for `talivo.org` with:

- landing page (`/`)
- policy/docs page (`/docs`) rendered from canonical markdown in `app/docs/policies/`
- feedback page (`/feedback`) posting to API `POST /api/v1/feedback`

## Run locally

```bash
cd marketing-web
npm install
cp .env.example .env
npm run dev
```

## Build

```bash
cd marketing-web
npm run build
```

## Deployment checklist (single Railway service with admin-web)

Use the combined deployment in `deploy/railway-web/` to serve:

- `talivo.org` -> marketing-web
- `www.talivo.org` -> canonical redirect to `talivo.org`
- `admin.talivo.org` -> admin-web

Set service variables:

- `PUBLIC_API_BASE_URL=https://archipelago-production.up.railway.app`
- `VITE_API_BASE_URL=https://archipelago-production.up.railway.app`
- `VITE_API_CLIENT_KEY=<same as API_CLIENT_SECRET>`

Configure API CORS (`CORS_ORIGINS`) to include:

- `https://talivo.org`
- `https://admin.talivo.org`

`www.talivo.org` redirects to `talivo.org`, so it should not appear as a
separate browser API origin.

Configure API feedback mail env vars:

- required: `FEEDBACK_TO_EMAIL`, `FEEDBACK_FROM_EMAIL`
- provider A: `FEEDBACK_RESEND_API_KEY`
- provider B: `FEEDBACK_SMTP_HOST` (+ optional SMTP auth)

## Single-source docs flow

- canonical policy docs: `app/docs/policies/*.md`
- app assets sync: `cd app && dart run tool/sync_policy_docs.dart`
- website `/docs` reads those markdown files directly during Astro build
