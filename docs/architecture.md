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
  worker[Worker user]
  adminWorker[Worker admin]
  cron[Cron runner]
  db[(PostgreSQL)]

  flutterApp -->|HTTP JSON| fastapi
  adminWeb -->|HTTP JSON| fastapi
  flutterApp -->|jpg / mp3| r2
  fastapi -->|enqueue in lfd_jobs| db
  fastapi -->|put on generate| r2
  worker -->|claim from lfd_jobs| db
  worker -->|put on generate| r2
  adminWorker -->|claim from lfd_jobs| db
  adminWorker -->|put on generate| r2
  cron --> db
```

Media: bytes in Cloudflare R2, index in Postgres (`image_mtime` / `audio_mtime`). FastAPI does not serve `/assets` when R2 is on; phones load `https://media.talivo.org`. See [media-r2.md](./media-r2.md). Heavy jobs are rows in the `lfd_jobs` table (the shared lfd-jobs queue): the API enqueues, the two workers claim them. No Redis. See [railway-heavy-jobs-setup.md](./railway-heavy-jobs-setup.md) and [scaling-railway.md](./scaling-railway.md).

## Subjects

There are four subjects: Symbols, Words, Phrases and Rules (`symbols`, `words`, `phrases`, `rules`
in rankings, trophies and push). Symbols are `user_symbol_card` rows over content files, Rules are
theory cards. Words and Phrases share one model: a concept (card) and a topic (deck), each with an
explicit kind, `words` or `sentences` (`concept.kind`, `topic.word_type`).

- **Kind and format are two things.** Kind is where the card lives: which subject shows it and
  which ranking it counts for. Format is what its content looks like: word format when
  `concept.word_type` holds a part of speech, sentence format otherwise (`lemma.entry_kind` follows
  it per language).
- **Decks** hold one kind; public or private is independent of it.
- **Level decks** are public words decks with a level name (`A1 Vocab`, `A1.3 Vocab`, or the
  legacy `Vocab A1 - ...`; test:
  `concept_service/cefr_topics.is_level_deck`). Only they give cards a level, a pack place and a
  shop entry. A user's card never gets these.
- **Classification.** Before the first lemma of a new card is made,
  `lemma_service/classification.py` asks the model once whether it is a word or a sentence (and a
  word's part of speech). This sets the format only; if it disagrees with the kind, the card gets
  `kind_suggestion` and the user decides. Only a card whose create request states its kind is
  classified (`needs_classification`); old app versions send none. When the model cannot be reached,
  the next language job of the card's setup tries again (not one that was waiting for the failed
  try); once all first language jobs are done `card_setup_service.py` clears the flag, and the card
  stays a sentence-format card of its kind.
- **Moves** (`kind_move_service.py`) change kind and deck links only: content and learning progress
  stay. The app says which decks cards leave before the user confirms a move or a suggestion;
  decks the user cannot see are counted, not named.
- **Cards due** counts both kinds; its push and bell row also carry the count per kind, and the app
  opens Phrases when only phrases are due, else Words.

## Repository Surfaces

- `app/`: Flutter client app (iOS and Android)
- Admin: the studio's shared admin in learnfromdata (`private/admin`), at `https://private.learnfromdata.ai/admin/talivo/`; see [learnfromdata-web-deployment.md](./learnfromdata-web-deployment.md)
- The public `learnfromdata.ai` studio site (also hosting `/talivo` and `/mesozoica`) lives in the separate [`dezwier/learnfromdata`](https://github.com/dezwier/learnfromdata) repo.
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

## FastAPI Structure

Primary entry points:
- `api/app/main.py`: thin ASGI export (`create_app()`)
- `api/app/core/app_factory.py`: lifespan, middleware, optional `/assets` (disk only when R2 is unset), router mount; errors, health routes, request ids, the client key and the database come from the shared `lfd_api` (`errors`, `server`, `requests`, `client_key`, `database`), the JWT and signed-in user from `lfd_account`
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

