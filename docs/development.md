# Development Guide

## Setup

### Prerequisites

- Python 3.9+
- Flutter SDK
- PostgreSQL
- Node.js (for Mermaid CLI, optional)

### Backend Setup

```bash
cd api
python -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate
pip install -r requirements.txt

# Set up environment variables (create .env file)
# DATABASE_URL=postgresql://user:pass@localhost/archipelago
# SECRET_KEY=your-secret-key
# etc.

# Run migrations
alembic upgrade head

# Start server
uvicorn app.main:app --reload
```

### Frontend Setup

```bash
cd app
flutter pub get
flutter run
```

#### Running with API key (production API)

The API is protected by an app-level API key. When running against production (Railway)—including **development on your iPhone**—use the `run` script so the key and Google Sign-In ID are loaded from `app/.env`:

```bash
cd app
cp .env.example .env   # one-time: then edit .env and set API_CLIENT_KEY, GOOGLE_WEB_CLIENT_ID
./run -d <device_id>         # debug (e.g. iPhone)
./run --release -d <device_id>  # release to device
```

**For release builds (IPA/App Store):**  
Ensure `app/.env` has `API_CLIENT_KEY` and `GOOGLE_WEB_CLIENT_ID`. Run `./run` once (or `./tool/prepare_api_key.sh` with .env loaded) so the key is baked in, then `flutter build ipa` or build from Xcode.

**"Could not run ... on iPhone" / "Error running application on iPhone" (build succeeded, install/launch failed):**  
- Try **debug** first (no `--release`): `./run -d <device_id>`. Debug uses development signing and often installs when release does not.  
- On the iPhone: **Settings → General → VPN & Device Management** → under Developer App, tap your team/profile → **Trust**.  
- Open the project in Xcode to see the exact error: `open ios/Runner.xcworkspace`, then **Product → Run** (select your iPhone). The report navigator or dialog will show the real failure (e.g. provisioning profile, untrusted device, or bundle ID not registered).  
- If your Apple Developer enrollment is still pending, use **debug** only; release to device may require a paid account and an App ID for `ai.learnfromdata.talivo`.

**If the app works on web but every API call is Forbidden (403) on iPhone:**  
The iOS build must include the API key. The key is **not** read from the server; it is baked into the app at build time. Do this before building the IPA:

1. Put the key in `app/.env`: `API_CLIENT_KEY=<same-64-char-hex-as-API_CLIENT_SECRET-on-Railway>` and `GOOGLE_WEB_CLIENT_ID=...`.
2. Run `./run` once (or `./tool/prepare_api_key.sh` after sourcing .env) so the key is written into `assets/config/api_key.txt`.
3. Then run `flutter build ipa` (or build from Xcode). Do not run `flutter clean` after step 2 without re-running step 2 before the next build.

**For Docker build (web):** pass the key via build arg:

```bash
docker build --build-arg API_CLIENT_KEY=<your-64-char-hex-key> -t myapp ./app
```

**For Railway (web service):** add `API_CLIENT_KEY` as a Variable in the web service settings. Railway passes it as a build arg to the Dockerfile.

**CORS (API on Railway):** If your web app is served from a different domain (e.g. `https://learnfromdata.ai`) and you see "blocked by CORS policy" in the browser, set the **API** service variable on Railway:

- **Variable:** `CORS_ORIGINS`
- **Value:** Your web app origin(s), comma-separated. Example:  
  `https://learnfromdata.ai`  
  or with multiple:  
  `https://learnfromdata.ai,http://localhost:8080`

The hosted admin at `https://learnfromdata.ai/talivo/admin` already shares the studio origin; add `https://www.learnfromdata.ai` as well. See [admin-web/README.md](../admin-web/README.md).

Redeploy the API service after adding the variable. The API uses this list to send `Access-Control-Allow-Origin` so the browser allows requests from your web app.

**Google Sign-In on web**: The web build requires a Google OAuth 2.0 **Web application** client ID.

1. In [Google Cloud Console](https://console.cloud.google.com/) → APIs & Services → Credentials, create an OAuth 2.0 Client ID of type **Web application** (same project as your iOS/Android app).
2. Add **Authorized JavaScript origins** (e.g. `http://localhost:PORT` for local, and your production URL).
3. Set the client ID in **two** places:
   - **`app/web/index.html`**: replace the placeholder in the `<meta name="google-signin-client_id" content="...">` tag with your Web client ID (e.g. `123456-xxx.apps.googleusercontent.com`).
   - **Build (optional but recommended)** so the Dart plugin gets it:  
     `flutter run -d chrome --dart-define=GOOGLE_WEB_CLIENT_ID=YOUR_WEB_CLIENT_ID.apps.googleusercontent.com`  
     or when building for production:  
     `flutter build web --dart-define=GOOGLE_WEB_CLIENT_ID=...`

If the Google button does nothing on web, check the browser console for errors and ensure the meta tag and (if used) dart-define match your Web client ID and that your origin is listed in the Google Cloud Console.

**Performance Note**: For web development, always use release mode for optimal performance:

```bash
# Run in release mode (5-10x faster than debug mode)
flutter run -d chrome --release

# Or build for production
flutter build web --release
```

Debug mode loads many scripts (DDC) and is significantly slower. Production builds use `--release` automatically (see `app/Dockerfile`).

## Database Migrations

### Create a Migration

```bash
cd api
alembic revision --autogenerate -m "description"
```

### Apply Migrations

```bash
alembic upgrade head
```

### Rollback Migration

```bash
alembic downgrade -1
```

## Documentation Maintenance

### Validate ERD

```bash
cd api
python scripts/validate_erd.py
```

### Validate Schemas

```bash
cd api
python scripts/validate_schemas.py
```

### Generate ERD Image (requires Node.js)

```bash
npm install -g @mermaid-js/mermaid-cli
mmdc -i api/ERD.md -o docs/images/erd.png
```

## Testing

### Backend Tests

```bash
cd api
pytest tests/ -v --cov=app --cov-report=term-missing --cov-fail-under=46
```

### Frontend Tests

```bash
cd app
flutter analyze --no-fatal-infos
flutter test
flutter test -d flutter-tester integration_test/
```

### Admin web (Vitest)

```bash
cd admin-web
npm test
```

## Testing strategy (repo)

- **Pyramid**: prefer fast unit/widget tests (`api/tests`, `app/test`) for regressions; use `integration_test/` for binding-level smoke (expand to real flows when CI has devices and secrets).
- **Coverage**: API enforces a minimum line gate via `--cov-fail-under` in CI (see root `readme.md`). Flutter publishes `coverage/lcov.info` as a CI artifact for trend review; no global Flutter % gate yet.
- **Flake policy**: integration and widget tests must avoid real network and real Firebase; keep fake/async boundaries explicit. If a test flakes, quarantine with a tracked issue rather than `skip` without ownership.

## Code Style

### Python

- Follow PEP 8
- Use type hints
- Format with `black` (if configured)
- Lint with `pylint` or `flake8` (if configured)

### Dart

- Follow Dart style guide
- Format with `dart format .`
- Analyze with `dart analyze`

## Refactor Workflow Guardrails

- For extraction-focused work, keep behavior unchanged and move code in small, reviewable slices.
- Preserve public API contracts unless the change is explicitly scoped as a contract update.
- Add regression tests around the moved logic before or during extraction when risk is high.
- Keep `setState` ownership narrow in Flutter screens; move async orchestration into controllers/coordinators.
- Keep FastAPI endpoint files thin; move branching business rules and reusable checks to `api/app/services/`.

## Unified Repo Tasks

Use root-level tasks to keep commands consistent across `api`, `app`, and `admin-web`:

```bash
make help
make api-test
make app-test
make app-integration-test
make admin-test
make test-all
make lint-all
make hotspot-check
```

Complexity hotspot checks are defined in `scripts/check_hotspots.py`.

## Git Workflow

1. Create feature branch
2. Make changes
3. Run validation scripts
4. Update documentation if needed
5. Commit changes
6. Push and create PR

## Common Tasks

### Adding a New Model

1. Create model in `api/app/models/`
2. Create Alembic migration: `alembic revision --autogenerate -m "add model"`
3. Update `api/ERD.md`
4. Run `validate_erd.py`
5. Create Pydantic schemas in `api/app/schemas/`
6. Update `docs/data-model.md`

### Adding a New API Endpoint

1. Create endpoint in `api/app/api/v1/endpoints/`
2. Add to router in `api/app/api/v1/__init__.py`
3. Create request/response schemas
4. Add business logic in `api/app/services/`
5. Test endpoint at `/docs`
6. Update `docs/api-flows.md` if new flow
7. Update `docs/api-documentation.md` overview

Auth/topic endpoint layout guardrail:
- Keep auth handlers in split modules: `auth_login.py`, `auth_linking.py`, `auth_profile.py`, `auth_subscription.py`
- Keep topic handlers in split modules: `topics_read.py`, `topics_write.py`, `topics_social.py`, `topics_sharing.py`
- Put reusable endpoint-local helper code in `auth_shared.py`; topic-domain helpers live in `app.services.topic_service.shared`

### Adding a New Frontend Feature

1. Create feature directory in `app/lib/src/features/`
2. Follow feature module structure (data/domain/presentation)
3. Create service for API calls
4. Create screens and widgets
5. Update `docs/api-flows.md` if new API interactions

## Troubleshooting

### Railway web deployment fails (flutter build web)

1. **Ensure `API_CLIENT_KEY` is set** in the web service Variables on Railway. Without it, the app builds but API calls will fail.
2. **Check build logs** – the actual error is often higher up in the logs than the final "Docker build failed" message.
3. **Dockerfile must be used** – the web service uses `app/railway.toml` with `builder = "DOCKERFILE"`. If Railway uses Nixpacks instead, set `RAILWAY_DOCKERFILE_PATH` to `Dockerfile` in the web service Variables.
4. **Memory** – Flutter web builds can use 2–4 GB. If the build OOMs, consider upgrading the Railway plan.

### Database Connection Issues

- Check `DATABASE_URL` in `.env`
- Ensure PostgreSQL is running
- Check database exists

### Migration Issues

- Check Alembic version: `alembic current`
- Review migration files for errors
- Consider manual migration if needed

### API Docs Not Updating

- Restart FastAPI server
- Clear browser cache
- Check endpoint is properly registered

### ERD Validation Fails

- Compare model fields with ERD fields
- Check for typos in field names
- Ensure all models are imported in `models/__init__.py`

