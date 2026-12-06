# Learn from Data web deployment

`learnfromdata.ai` (studio site plus the Talivo and Mesozoica product, legal and contact pages) lives in its own repo, [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata), under `website/`. The domains, DNS, Railway service settings and smoke tests are documented in that repo's `website/README.md`.

## Admin

Talivo's admin is the studio's shared admin, at `https://private.learnfromdata.ai/admin/talivo/`, built from learnfromdata's `private/admin` into the `learnfromdata-web` image (no service of its own). Spec: learnfromdata `shared/admin/SPEC.md`.

- **Users** and **Ops** call this API's `/api/v1/admin/lfd` (lfd-admin, `app/api/v1/endpoints/admin_lfd.py`).
- Talivo's own pages (Cards, Learn, Guides, Report, Config) call its `/api/v1/admin/...` endpoints.
- The site's nginx forwards `/admin/talivo/api/` to this API with `X-API-Key` and `X-Admin-Gateway-Key`; the API acts as `ADMIN_GATEWAY_USER_EMAIL`. On `learnfromdata-web` these are `TALIVO_API_CLIENT_KEY` and `TALIVO_ADMIN_GATEWAY_KEY` (the API's `API_CLIENT_SECRET` and `ADMIN_GATEWAY_KEY`).

## API settings the site relies on

- `CORS_ORIGINS` on the API service includes `https://learnfromdata.ai,https://www.learnfromdata.ai`, for the contact forms.
- Contact form email (`POST /api/v1/feedback`) needs `FEEDBACK_TO_EMAIL` and `FEEDBACK_FROM_EMAIL`, plus either `FEEDBACK_RESEND_API_KEY` or the `FEEDBACK_SMTP_*` settings.
