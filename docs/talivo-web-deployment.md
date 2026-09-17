# Talivo Web Deployment

`talivo.org` and `admin.talivo.org` are **redirect-only**. Canonical pages:

- `https://learnfromdata.ai/talivo` — Talivo product site
- `https://learnfromdata.ai/talivo/admin` — admin SPA

See [`learnfromdata-web-deployment.md`](./learnfromdata-web-deployment.md) for the combined `learnfromdata.ai` service.

The redirect container is `deploy/railway-web/`.

## 1) Railway service

Keep the existing combined web service (the one that currently has `talivo.org` attached).

1. Repo root (`/`) as the Docker context.
2. Config-as-code path:

```text
deploy/railway-web/railway.toml
```

3. Deploy latest commit. No Node build args are required anymore.

## 2) Redirect map

| Request | Destination |
| --- | --- |
| `https://talivo.org/` | `https://learnfromdata.ai/talivo/` |
| `https://talivo.org/docs` | `https://learnfromdata.ai/talivo/privacy` |
| `https://talivo.org/feedback` | `https://learnfromdata.ai/talivo/contact` |
| `https://www.talivo.org/admin/` | `https://learnfromdata.ai/talivo/admin/` |
| `https://admin.talivo.org/` | `https://learnfromdata.ai/talivo/admin/` |
| `https://admin.talivo.org/ops` | `https://learnfromdata.ai/talivo/admin/ops` |

DNS for `talivo.org`, `www.talivo.org`, and `admin.talivo.org` stays on this service.

## 3) API CORS

Keep the old origins until redirects are confirmed, and include the new origin:

```text
https://learnfromdata.ai,https://www.learnfromdata.ai,https://talivo.org,https://www.talivo.org,https://admin.talivo.org
```

## 4) Feedback email delivery (`POST /api/v1/feedback`)

Unchanged. Required on the API service:

- `FEEDBACK_TO_EMAIL`
- `FEEDBACK_FROM_EMAIL`

Choose one provider:

- Resend: `FEEDBACK_RESEND_API_KEY`
- SMTP: `FEEDBACK_SMTP_HOST`, `FEEDBACK_SMTP_PORT`, `FEEDBACK_SMTP_USERNAME`, `FEEDBACK_SMTP_PASSWORD`, `FEEDBACK_SMTP_USE_TLS`

## 5) Policy/documentation single source

Canonical Talivo docs live in `app/docs/policies/`.

Used by:

- Flutter legal/policy screens via synced assets in `app/assets/policies/`
- public pages at `https://learnfromdata.ai/talivo/privacy` (and `/terms`, `/community`, `/delete-account`, `/delete-data`)

Sync after policy edits:

```bash
cd app
dart run tool/sync_policy_docs.dart
```
