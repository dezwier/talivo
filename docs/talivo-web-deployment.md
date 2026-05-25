# Talivo Web Deployment

This setup uses one Railway service/container to serve the web domains:

- `talivo.org` -> `marketing-web`
- `www.talivo.org` -> canonical 301 redirect to `talivo.org`
- `admin.talivo.org` -> `admin-web`

The host-based routing config is in `deploy/railway-web/nginx.conf`.

## 1) Railway service (single service for both sites)

1. Open your existing admin Railway service.
2. Set deployment to repo root (`/`) so Docker can access both `marketing-web/` and `admin-web/`.
3. Set config-as-code path to:

```text
deploy/railway-web/railway.toml
```

4. Deploy latest commit.

### Required service variables

- `PUBLIC_API_BASE_URL=https://archipelago-production.up.railway.app`
- `VITE_API_BASE_URL=https://archipelago-production.up.railway.app`
- `VITE_API_CLIENT_KEY=<same value as API service API_CLIENT_SECRET>`

## 2) Railway custom domains

Attach all three domains to this same service. `www.talivo.org` is intentionally
attached so nginx can redirect it to the canonical apex host.

- `talivo.org`
- `www.talivo.org`
- `admin.talivo.org`

Railway will show DNS target values for each domain. Use those values in Namecheap.

## 3) Namecheap DNS

In Namecheap -> Domain -> Advanced DNS:

1. Create/update host records:
   - host `@` -> Railway target for `talivo.org`
   - host `www` -> Railway target for `www.talivo.org` (or same target)
   - host `admin` -> Railway target for `admin.talivo.org`
2. Remove conflicting old records for `@`, `www`, and `admin`.
3. Wait for DNS propagation and certificate issuance.

## 4) API configuration

Set API CORS to include the canonical web origin and admin origin:

```text
https://talivo.org,https://admin.talivo.org
```

Do not rely on `www.talivo.org` as an API origin; it redirects to
`https://talivo.org` before feedback/admin browser requests are made.

## 5) Feedback email delivery (`POST /api/v1/feedback`)

Required:

- `FEEDBACK_TO_EMAIL`
- `FEEDBACK_FROM_EMAIL`

Choose one provider:

- Resend: `FEEDBACK_RESEND_API_KEY`
- SMTP: `FEEDBACK_SMTP_HOST`, `FEEDBACK_SMTP_PORT`, `FEEDBACK_SMTP_USERNAME`, `FEEDBACK_SMTP_PASSWORD`, `FEEDBACK_SMTP_USE_TLS`

## 6) Policy/documentation single source

Canonical docs live in `app/docs/policies/`.

Used by:

- Flutter legal/policy screens via synced assets in `app/assets/policies/`
- marketing docs page in `marketing-web/src/pages/docs.astro`

Sync after policy edits:

```bash
cd app
dart run tool/sync_policy_docs.dart
```
