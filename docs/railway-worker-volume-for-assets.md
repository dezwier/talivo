# Concept images and audio on Railway

Superseded. Canonical contract: **[media-r2.md](./media-r2.md)**.

Production media is **Cloudflare R2** + Postgres mtimes. FastAPI does not serve `/assets` when R2 is on. Code does not depend on `/data/assets`. Unmount that volume after a green deploy, then a second API replica is allowed.

Do **not** attach a worker volume for images. Workers put straight to R2.

`ASSETS_PUBLISH_BASE_URL` is only the admin-cron fallback when R2 credentials are unset (local / tests).

DB backups (`./scripts/download_railway_data.sh`) still cover Postgres. JPEG/MP3 on a Railway volume are leftover; the bucket is the copy that matters.
