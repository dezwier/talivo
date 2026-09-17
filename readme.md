# Talivo

A language learning application with spaced repetition (Leitner system) for vocabulary acquisition.

## Project Structure

- **Frontend**: Flutter app (`app/`)
- **Backend**: FastAPI Python API (`api/`)
- **Admin web**: Internal dashboard (`admin-web/`); production URL `https://learnfromdata.ai/talivo/admin`
- **Studio web**: Company site for learnfromdata.ai (`learnfromdata-web/`); also serves `/talivo` and `/mesozoica`
- **Marketing web**: Previous Talivo marketing site (`marketing-web/`); kept in repo, not served on learnfromdata.ai
- **Database**: PostgreSQL

## Documentation

Comprehensive documentation is available in the [`docs/`](./docs/) directory:

- **[Documentation Index](./docs/README.md)** - Overview of all documentation
- **[Data Model](./docs/data-model.md)** - Database schema and entity relationships
- **[API Flows](./docs/api-flows.md)** - Frontend-to-backend interaction flows
- **[Architecture](./docs/architecture.md)** - System architecture and design
- **[API Documentation](./docs/api-documentation.md)** - API endpoint reference

## Quick Start

### Backend

```bash
cd api
python -m venv venv
source venv/bin/activate  # On Windows: venv\Scripts\activate
pip install -r requirements.txt
# Set up database and run migrations
uvicorn app.main:app --reload
```

API docs available at: http://localhost:8000/docs

### Frontend

```bash
cd app
flutter pub get
flutter run
```

**Running against production API** requires keys in `app/.env`: copy `app/.env.example` to `app/.env`, set `API_CLIENT_KEY` and `GOOGLE_WEB_CLIENT_ID`, then `./run -d <device>` (see [docs/development.md](docs/development.md#running-with-api-key-production-api)).

**For web development with optimal performance**, use release mode:

```bash
# Run in release mode (much faster, 5-10x performance improvement)
flutter run -d chrome --release

# Or build for web
flutter build web --release
# Then serve the build/web directory with any static file server
```

**Note**: Debug mode (default) loads many scripts and is significantly slower. Always use `--release` flag for production builds and performance testing.

## Testing

- **API**: From repo root, `cd api && pip install -r requirements.txt -r requirements-dev.txt && pytest tests/ -v`. Match CI coverage gate: `pytest tests/ -v --cov=app --cov-report=term-missing --cov-fail-under=46` (see [`api/.coveragerc`](api/.coveragerc); raise the floor as coverage improves).
- **Flutter**: `cd app && flutter analyze && flutter test` (CI runs `flutter analyze --no-fatal-infos` until info-level lint debt is cleared). Coverage: `flutter test --coverage` (CI uploads `coverage/lcov.info` as an artifact; no global coverage gate yet).
- **Admin web**: `cd admin-web && npm test` (Vitest); `npm run lint` and `npm run build` as in CI.
- **Marketing web**: `cd marketing-web && npm ci && npm run build`
- **Studio web**: `cd learnfromdata-web && npm ci && npm run build`
- CI runs one **API** job: pytest on SQLite (with coverage gate) then the same suite on PostgreSQL for parity, plus Flutter, admin-web, marketing-web build, and guardrails on push and pull requests to `main`.

## Database ERD

See [`api/ERD.md`](./api/ERD.md) for the Entity Relationship Diagram (Mermaid format).

## Keeping Documentation Updated

See [`docs/README.md`](./docs/README.md) for information on tools and processes to keep documentation up-to-date.

