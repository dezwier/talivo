# Learn from Data web deployment

Studio site for `learnfromdata.ai`, plus Talivo product/legal/contact, Talivo admin, Talivo Flutter web, and Mesozoica product/legal/contact pages, served by one Railway container. Mesozoica Flutter web is a separate Railway service, reverse-proxied at `/mesozoica/app/`.

| Path | App |
| --- | --- |
| `/` | Studio overview (`learnfromdata-web`) |
| `/talivo` | Talivo product page (phone embed of `/talivo/app/`) |
| `/talivo/app/` | Talivo Flutter web |
| `/talivo/privacy` (and `/terms`, `/community`, `/delete-account`, `/delete-data`) | Talivo legal |
| `/talivo/contact` | Talivo contact form |
| `/talivo/admin` | Talivo admin SPA (`admin-web`) |
| `/mesozoica` | Mesozoica product page (phone embed of `/mesozoica/app/`) |
| `/mesozoica/app/` | Mesozoica Flutter web (proxied) |
| `/mesozoica/privacy` (and `/terms`, `/delete-account`, `/delete-data`) | Mesozoica legal |
| `/mesozoica/contact` | Mesozoica contact form |

Do not attach `talivo.org` / `www.talivo.org` / `admin.talivo.org`. Keep `media.talivo.org` on Cloudflare R2.

## 1) Railway service

1. Service name: `learnfromdata-web` in the Talivo Railway project.
2. Source: GitHub repo `dezwier/archipelago`, **root directory `/`** (repo root, not `learnfromdata-web/`).
3. Config file path: `deploy/learnfromdata-site/railway.toml` (uses `deploy/learnfromdata-site/Dockerfile`).
4. Watch patterns: `learnfromdata-web/**`, `admin-web/**`, `app/**`, `api/assets/images/languages/**`, `deploy/learnfromdata-site/**`.

### Required build variables

Same values as the former Talivo combined web service:

- `PUBLIC_API_BASE_URL=https://archipelago-production.up.railway.app`
- `VITE_API_BASE_URL=https://archipelago-production.up.railway.app`
- `VITE_API_CLIENT_KEY=<same value as API service API_CLIENT_SECRET>`
- `API_CLIENT_KEY=<same value as VITE_API_CLIENT_KEY>` — baked into Talivo Flutter web. If unset, the Dockerfile falls back to `VITE_API_CLIENT_KEY`.

Optional (Dockerfile already defaults this for production):

- `VITE_BASE_PATH=/talivo/admin/`

### Runtime variables

- `MESOZOICA_APP_UPSTREAM` — public origin of the Mesozoica Flutter web Railway service, with no path (e.g. `https://mesozoica-web-production.up.railway.app`). nginx reverse-proxies `/mesozoica/app/` to that host. Until it is set, `/mesozoica/app/` returns a proxy error.

Google Sign-In for Talivo web: add `https://learnfromdata.ai` and `https://www.learnfromdata.ai` as Authorized JavaScript origins on the existing Web OAuth client.

## 2) Custom domains

Attach both:

- `learnfromdata.ai`
- `www.learnfromdata.ai`

Railway prints CNAME/ALIAS and ownership TXT records. Add those in Namecheap → Domain → Advanced DNS. Remove parking A records on `@` that conflict. Certificates issue after TXT verification.

Current required records for this service (do not remove MX or the existing SPF TXT used for email):

| Type | Host | Value |
| --- | --- | --- |
| CNAME / ALIAS | `@` | `abckp2yc.up.railway.app` |
| TXT | `_railway-verify` | `railway-verify=d103389ffb8982a1b4c6733783478d502a7c56fea9e15af77c230d92343cbc27` |
| CNAME | `www` | `qxsjg4a4.up.railway.app` |
| TXT | `_railway-verify.www` | `railway-verify=da73fd6f9d11bf5870eed6fceda2e87271d6a13709a0c0bd13ee1a2ed0201499` |

Namecheap cannot put a true CNAME on `@`; use their **ALIAS** or **CNAME Flattening** record for the apex.

Until DNS is updated, the site is live at `https://learnfromdata-web-production.up.railway.app`.

## 3) API CORS

On the Talivo **api** service, `CORS_ORIGINS` must include the studio origin (admin login, contact form, and Talivo Flutter web):

```text
https://learnfromdata.ai,https://www.learnfromdata.ai
```

On the Mesozoica **api** service, include the same origins so the phone embed can call the game API.

## 4) Feedback email delivery (`POST /api/v1/feedback`)

Required on the API service for the Talivo and Mesozoica contact forms:

- `FEEDBACK_TO_EMAIL`
- `FEEDBACK_FROM_EMAIL`

Choose one provider:

- Resend: `FEEDBACK_RESEND_API_KEY`
- SMTP: `FEEDBACK_SMTP_HOST`, `FEEDBACK_SMTP_PORT`, `FEEDBACK_SMTP_USERNAME`, `FEEDBACK_SMTP_PASSWORD`, `FEEDBACK_SMTP_USE_TLS`

## 5) Local Docker smoke test

Combined container (from repo root):

```bash
docker build -f deploy/learnfromdata-site/Dockerfile \
  --build-arg VITE_API_CLIENT_KEY=your-key \
  --build-arg API_CLIENT_KEY=your-key \
  -t learnfromdata-site .
docker run -p 8080:8080 -e PORT=8080 \
  -e MESOZOICA_APP_UPSTREAM=https://your-mesozoica-web.up.railway.app \
  learnfromdata-site
```

Open `http://localhost:8080`, `http://localhost:8080/talivo`, `http://localhost:8080/talivo/app/`, and `http://localhost:8080/mesozoica`.

Studio-only (no Talivo mount):

```bash
cd learnfromdata-web
docker build -t learnfromdata-web .
docker run -p 8080:8080 -e PORT=8080 learnfromdata-web
```
