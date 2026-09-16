# Learn from Data web deployment

Studio site for `learnfromdata.ai`, served by a dedicated Railway service in the Talivo project.

- `learnfromdata.ai` and `www.learnfromdata.ai` -> `learnfromdata-web`

This is independent of [`talivo-web-deployment.md`](./talivo-web-deployment.md) (`talivo.org` + `admin.talivo.org`).

Those custom domains previously pointed at the Flutter `app-web` service. After this cutover, `app-web` remains available on its Railway hostname only.

## 1) Railway service

1. Add a service named `learnfromdata-web` in the same Railway project as Talivo.
2. Source: this GitHub repo, root directory `learnfromdata-web`.
3. Config file path: `learnfromdata-web/railway.toml` (uses `learnfromdata-web/Dockerfile`).
4. Watch patterns: `learnfromdata-web/**`.
5. No build-time environment variables are required.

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

## 3) GitHub auto-deploys (after this folder is on `main`)

The first release was a CLI upload of `learnfromdata-web/`. After the directory is on `main`, connect the service source in Railway:

- Repo: `dezwier/archipelago`
- Root directory: `/learnfromdata-web`
- Config: `learnfromdata-web/railway.toml`
- Watch patterns: `learnfromdata-web/**`

Do not connect GitHub until the files exist on `main`, or Railway will build an empty tree and replace the working deploy.

## 4) Local Docker smoke test

```bash
cd learnfromdata-web
docker build -t learnfromdata-web .
docker run -p 8080:8080 -e PORT=8080 learnfromdata-web
```

Open `http://localhost:8080`.
