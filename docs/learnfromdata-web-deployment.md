# Learn from Data web deployment

`learnfromdata.ai` (studio site plus the Talivo and Mesozoica product, legal and contact pages) lives in its own repo, [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata), under `website/`. The domains, DNS, Railway service settings and smoke tests are documented in that repo's `website/README.md`.

This repo only provides the **Talivo admin SPA** served at `https://learnfromdata.ai/talivo/admin`.

| Path | Served by |
| --- | --- |
| `/`, `/talivo/*`, `/mesozoica/*` | `learnfromdata-web` service, built from `dezwier/learnfromdata` (`/website`) |
| `/talivo/admin/*` | proxied by the site's nginx (prefix stripped) to the `admin-web` service below |

## `admin-web` Railway service

1. Project: Talivo (`reliable-spontaneity`), service `admin-web`, production environment.
2. Source: GitHub `dezwier/archipelago`, branch `main`, **root directory `/admin-web`**, Dockerfile build, watch pattern `/admin-web/**`.
3. Private networking endpoint: `admin-web` (reached as `http://admin-web.railway.internal:8080`). No public domain.
4. Variables:
   - `VITE_BASE_PATH=/talivo/admin/`. Asset URLs must carry the public prefix.
   - `VITE_API_BASE_URL` and `VITE_API_CLIENT_KEY` reference the `learnfromdata-web` service variables. `VITE_API_CLIENT_KEY` equals the API's `API_CLIENT_SECRET`.
   - `PORT=8080`. nginx listens on IPv4 and IPv6, which private networking needs.

The site service sets `ADMIN_UPSTREAM=http://admin-web.railway.internal:8080`. If private networking misbehaves, give `admin-web` a public Railway domain and point `ADMIN_UPSTREAM` at it.

## API settings the site relies on

- `CORS_ORIGINS` on the API service includes `https://learnfromdata.ai,https://www.learnfromdata.ai`. This is needed for admin login and the contact forms.
- Contact form email (`POST /api/v1/feedback`) needs `FEEDBACK_TO_EMAIL` and `FEEDBACK_FROM_EMAIL`, plus either `FEEDBACK_RESEND_API_KEY` or the `FEEDBACK_SMTP_*` settings.

## Local admin check with the production base path

```bash
cd admin-web
VITE_BASE_PATH=/talivo/admin/ npm run build   # dist/index.html references /talivo/admin/assets/...
```
