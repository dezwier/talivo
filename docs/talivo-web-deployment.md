# Talivo public URLs

Canonical pages live on `learnfromdata.ai`. Keep `talivo.org`, `www.talivo.org`, and `admin.talivo.org` as **301 hosts** until shipped apps stop opening those URLs.

App **1.4.1** still links the paywall to `https://talivo.org/docs#privacy` and `#terms`. Detaching those hosts returns Railway's `Application not found` JSON instead of the privacy policy.

Canonical pages:

- `https://learnfromdata.ai/talivo` — Talivo product site
- `https://learnfromdata.ai/talivo/admin` — admin SPA
- `https://learnfromdata.ai/talivo/privacy` (and `/terms`, `/community`, `/delete-account`, `/delete-data`)
- `https://learnfromdata.ai/talivo/contact`
- `https://learnfromdata.ai/talivo/docs#privacy` (and `#terms`) — shim for old paywall / marketing URLs

See [`learnfromdata-web-deployment.md`](./learnfromdata-web-deployment.md) for the combined `learnfromdata.ai` service.

Keep the **domain** registered: phones load media from `https://media.talivo.org`. Do not delete that host or its Cloudflare R2 CNAME.

## Redirects

Prefer attaching `talivo.org`, `www.talivo.org`, and `admin.talivo.org` to the **learnfromdata-web** service. `deploy/learnfromdata-site/nginx.conf` 301s those Host headers:

| Request | Destination |
| --- | --- |
| `https://talivo.org/` | `https://learnfromdata.ai/talivo/` |
| `https://talivo.org/docs#privacy` | `https://learnfromdata.ai/talivo/docs#privacy` → privacy policy |
| `https://talivo.org/docs#terms` | `https://learnfromdata.ai/talivo/docs#terms` → terms |
| `https://www.talivo.org/admin/` | `https://learnfromdata.ai/talivo/admin/` |
| `https://admin.talivo.org/` | `https://learnfromdata.ai/talivo/admin/` |
| `https://admin.talivo.org/ops` | `https://learnfromdata.ai/talivo/admin/ops` |

If those domains are still on a dedicated Railway service, keep config-as-code at `deploy/railway-web/railway.toml` (same map). Do not leave the hosts pointing at a deleted service.

Do **not** remove Namecheap ALIAS/CNAME records for `@`, `www`, or `admin` until a store release with `https://learnfromdata.ai/talivo/privacy` is on the paywall and old installs are no longer material. Leave `media` and MX/SPF in place.
