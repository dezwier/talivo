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

#### Keys and putting the app on your phone

The API is protected by an app-level API key, baked in at build time. Keys live in `app/.dart_defines.json` (gitignored), the same way in every studio app (learnfromdata `shared/release`):

```bash
cd app
cp .dart_defines.json.example .dart_defines.json   # one-time: set API_CLIENT_KEY (= API_CLIENT_SECRET on Railway)
```

From the repo root:

```bash
make run-app    # debug, on any device
make phone      # release build, installed on the connected iPhone or Android phone
make ios        # IPA for TestFlight
make android    # App Bundle for Google Play
```

Besides the API key, every request carries a Firebase App Check token (`X-Firebase-AppCheck`, shared `lfd_app_check` / `lfd-app-check`, learnfromdata `shared/app_check/SPEC.md`). The API only counts them (search the Railway logs for `App Check`) until `APP_CHECK_ENFORCE=1` is set; the paths it would then enforce are in `api/app/core/app_check.py`. Debug builds use the debug provider: add the token the app prints on first run in the Firebase console (App Check, Apps, Manage debug tokens).

`app/tool/prebuild.sh` runs before each of these builds (policy texts, a plugin manifest patch).

**Install on the iPhone fails (build succeeded):**
- On the iPhone: **Settings → General → VPN & Device Management** → your developer profile → **Trust**.
- Open `app/ios/Runner.xcworkspace` in Xcode and **Product → Run** to see the real signing error.

**Every API call is Forbidden (403):** `API_CLIENT_KEY` is missing or wrong in `app/.dart_defines.json`.

**CORS (API on Railway):** If the studio or admin at `https://learnfromdata.ai` is blocked by CORS, set the **API** service variable on Railway:

- **Variable:** `CORS_ORIGINS`
- **Value:** Your web app origin(s), comma-separated. Example:  
  `https://learnfromdata.ai`  
  or with multiple:  
  `https://learnfromdata.ai,http://localhost:8080`

Add `https://www.learnfromdata.ai` as well. (The admin calls the API through the site's nginx, so it needs no CORS entry.)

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

Debug mode loads many scripts (DDC) and is significantly slower. Production builds use `--release` automatically.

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

Use root-level tasks to keep commands consistent across `api` and `app`:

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

Complexity hotspot checks are defined in learnfromdata `shared/ci/check_hotspots.py`.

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

### Flutter web is not hosted

Talivo and Mesozoica are mobile apps. Production does not serve a Flutter web build. Local `flutter run -d chrome` remains optional for development.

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

