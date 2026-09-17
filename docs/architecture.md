# Architecture Documentation

This document defines the repository structure and layer boundaries.
For request/response sequence examples, use `docs/api-flows.md`.
For extraction guardrails, use `docs/refactor-boundaries.md`.

## System Topology

```mermaid
flowchart LR
  flutterApp[Flutter app]
  adminWeb[Admin web]
  fastapi[FastAPI API]
  r2[R2 CDN]
  redis[Redis]
  worker[ARQ user worker]
  adminWorker[ARQ admin worker]
  cron[Cron runner]
  db[(PostgreSQL)]

  flutterApp -->|HTTP JSON| fastapi
  adminWeb -->|HTTP JSON| fastapi
  flutterApp -->|jpg / mp3| r2
  fastapi --> db
  fastapi --> redis
  fastapi -->|put on generate| r2
  worker --> redis
  worker --> db
  worker -->|put on generate| r2
  adminWorker --> redis
  adminWorker --> db
  adminWorker -->|put on generate| r2
  cron --> db
```

Media: bytes in Cloudflare R2, index in Postgres (`image_mtime` / `audio_mtime`). FastAPI does not serve `/assets` when R2 is on; phones load `https://media.talivo.org`. See [media-r2.md](./media-r2.md). Redis backs the ARQ job queue, shared rate limits, and platform-config version bumps. See [scaling-railway.md](./scaling-railway.md) and [railway-heavy-jobs-setup.md](./railway-heavy-jobs-setup.md).

## Repository Surfaces

- `app/`: Flutter client app (mobile/web)
- `admin-web/`: React + TypeScript admin dashboard (canonical: `https://learnfromdata.ai/talivo/admin`)
- `marketing-web/`: Public Astro Talivo marketing site (canonical: `https://learnfromdata.ai/talivo`)
- `learnfromdata-web/`: Public Astro studio site for `learnfromdata.ai` (also hosts `/mesozoica` legal pages)
- `api/`: FastAPI backend with SQLModel + Alembic
- `docs/`: architecture, flows, and refactor guidance
- `scripts/`: repo-level tooling (including hotspot checks)

## Flutter App Structure

Primary entry points:
- `app/lib/main.dart`: provider bootstrapping and app startup
- `app/lib/src/core/api/api_client.dart`: shared HTTP client and auth token handling

Feature-oriented structure:

```text
app/lib/src/
  features/<feature>/
    data/
    domain/
    presentation/
  core/
  common_widgets/
  constants/
  utils/
```

Runtime state model:
- Global app state via providers in `features/shared/providers`
- Feature orchestration in `presentation/controllers`
- UI composition in `presentation/screens` and `presentation/widgets`
- Auth transport currently lives in `features/profile/data/auth_*.dart` while auth session state is centralized in `features/shared/providers/auth_provider.dart`; keep this split explicit when moving files.

Hierarchy normalization rules:
- Cross-feature UI must live in `features/shared/presentation` or `common_widgets` (not in a single feature folder with cross-feature consumers).
- Large screen/state files should split into `*_coordinator.dart`, `*_formatter.dart`, or dedicated helper parts owned by the same feature.
- App shell files under `app/lib/src/` should orchestrate navigation and delegate feature logic to feature-level coordinators.

## Admin Web Structure

Primary entry points:
- `admin-web/src/main.tsx`
- `admin-web/src/App.tsx`

Feature-oriented structure:

```text
admin-web/src/
  features/
  components/
  lib/
    contracts/
```

Current direction:
- Keep tab components focused on rendering/composition
- Move endpoint/query logic to `lib/contracts` and helper modules

## FastAPI Structure

Primary entry points:
- `api/app/main.py`: thin ASGI export (`create_app()`)
- `api/app/core/app_factory.py`: lifespan, middleware, optional `/assets` (disk only when R2 is unset), router mount
- `api/app/api/v1/__init__.py`: v1 route aggregation

Core layout:

```text
api/app/
  api/v1/endpoints/
  services/
  crons/jobs/
  worker.py
  schemas/
  models/
  core/
```

Routing shape:
- Versioned under `/api/v1`
- Domain split examples:
  - Auth: `auth_login.py`, `auth_linking.py`, `auth_profile.py`, `auth_subscription.py`
  - Topics: `topics_read.py`, `topics_write.py`, `topics_social.py`, `topics_sharing.py`

Service hierarchy rules:
- Endpoint modules should import domain helpers from `services/*`, not from sibling endpoint modules.
- Shared topic-domain helpers are canonical in `services/topic_service/*`; endpoint-level helpers are compatibility shims only.
- Large services should extract cohesive helper modules while keeping stable import surfaces for endpoints.

Worker + cron topology:
- API requests are served by `main.py` and routers under `api/v1/endpoints/`.
- Long-running prefill/maintenance tasks run in worker/cron paths (`worker.py`, `crons/jobs/`), with shared query/business logic expected to stay in `services/` so HTTP and background jobs reuse the same implementation.

## Canonical Layer Boundaries

Backend:
- Endpoints: request parsing, auth context, HTTP mapping
- Services: business rules, cross-model workflows, query orchestration
- Schemas: transport contracts only
- Models: persistence mapping only

Flutter:
- Screens/state: lifecycle wiring and composition
- Controllers/coordinators: async orchestration and transitions
- Data services: transport/parsing
- Domain models: feature entities/value objects

Admin web:
- Feature tabs: compose UI and invoke hooks/contracts
- Contracts/helpers: API URLs, query params, response normalization

## What Belongs Elsewhere

- Request sequence diagrams and endpoint examples: `docs/api-flows.md`
- Refactor rules/checklists: `docs/refactor-boundaries.md`
- Hotspot prioritization: `docs/refactor-roadmap-hotspots.md`

