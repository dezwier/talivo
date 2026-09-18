# Talivo public URLs

`talivo.org`, `www.talivo.org`, and `admin.talivo.org` are retired. Do not attach them to Railway.

Canonical pages:

- `https://learnfromdata.ai/talivo` — Talivo product site
- `https://learnfromdata.ai/talivo/app/` — Talivo Flutter web (phone embed + full tab)
- `https://learnfromdata.ai/talivo/admin` — admin SPA
- `https://learnfromdata.ai/talivo/privacy` (and `/terms`, `/community`, `/delete-account`, `/delete-data`)
- `https://learnfromdata.ai/talivo/contact`

See [`learnfromdata-web-deployment.md`](./learnfromdata-web-deployment.md) for the combined `learnfromdata.ai` service.

Keep the **domain** registered: phones load media from `https://media.talivo.org`. Do not delete that host or its Cloudflare R2 CNAME.

In Namecheap → Advanced DNS, remove the Railway ALIAS/CNAME records for `@`, `www`, and `admin` (and any `_railway-verify` TXT for those hosts). Leave `media` and MX/SPF if you still use them.
