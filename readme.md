# Talivo

A language learning application with spaced repetition (Leitner system) for vocabulary acquisition.

## Project Structure

- **Frontend**: Flutter app (`app/`)
- **Backend**: FastAPI Python API (`api/`)
- **Admin**: `https://private.learnfromdata.ai/admin/talivo/`, the studio's shared admin in [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata) (`private/admin`, Talivo's own pages under `src/apps/talivo/`). Its Users and Ops pages call `/api/v1/admin/lfd` (lfd-admin); Talivo's own pages call its `/api/v1/admin/...` endpoints.
- **Studio web**: The learnfromdata.ai site (including `/talivo` and `/mesozoica` pages) lives in the separate repo [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata)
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

**Running against production API** needs the API key: copy `app/.dart_defines.json.example` to `app/.dart_defines.json` and set `API_CLIENT_KEY`. Then `make run-app`, or `make phone` for a release build on your phone (see [docs/development.md](docs/development.md#keys-and-putting-the-app-on-your-phone)).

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
- CI runs one **API** job: pytest on SQLite (with coverage gate) then the same suite on PostgreSQL for parity, plus Flutter and guardrails on pushes to `development` and on pull requests.

## Database ERD

See [`api/ERD.md`](./api/ERD.md) for the Entity Relationship Diagram (Mermaid format).

## Keeping Documentation Updated

See [`docs/README.md`](./docs/README.md) for information on tools and processes to keep documentation up-to-date.

