# Talivo Marketing Website

Static Astro site for Talivo marketing. Canonical production URL is `https://learnfromdata.ai/talivo` (built with `PUBLIC_BASE_PATH=/talivo`). Local `npm run dev` still serves at `/`.

- landing page (`/`)
- policy/docs page (`/docs`) rendered from canonical markdown in `app/docs/policies/`
- feedback page (`/feedback`) posting to API `POST /api/v1/feedback`

`talivo.org` 301s to the canonical path. See [`docs/talivo-web-deployment.md`](../docs/talivo-web-deployment.md).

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

Production (path prefix):

```bash
PUBLIC_BASE_PATH=/talivo PUBLIC_SITE_URL=https://learnfromdata.ai npm run build
```

## Deployment

Canonical hosting is the combined `learnfromdata.ai` container:

See [`docs/learnfromdata-web-deployment.md`](../docs/learnfromdata-web-deployment.md).

Set API CORS (`CORS_ORIGINS`) to include:

- `https://learnfromdata.ai`
- `https://www.learnfromdata.ai`

Configure API feedback mail env vars:

- required: `FEEDBACK_TO_EMAIL`, `FEEDBACK_FROM_EMAIL`
- provider A: `FEEDBACK_RESEND_API_KEY`
- provider B: `FEEDBACK_SMTP_HOST` (+ optional SMTP auth)

## Single-source docs flow

- canonical policy docs: `app/docs/policies/*.md`
- app assets sync: `cd app && dart run tool/sync_policy_docs.dart`
- website `/docs` reads those markdown files directly during Astro build
