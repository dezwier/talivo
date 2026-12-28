# AGENTS.md

Guidance for AI agents and humans working in this repo. Keep this file short
and stable; expand `docs/` for deep-dive material.

## Vocabulary: when to use what name

Flutter side. The codebase uses several overlapping suffixes; pick the one
that matches the role and avoid inventing new variants.

- **`*_state.dart`** — the `State<T>` half of a `StatefulWidget` (e.g.
  `dictionary_screen_state.dart`). Owns `initState`/`dispose`, calls
  `setState`, holds widget-lifetime fields. One per `StatefulWidget`. Never
  use this suffix for a `StatelessWidget` — an "empty state" or "error state"
  screen is a `*_view.dart`. The single sanctioned exception is
  `shared/domain/base_filter_state.dart`, where "state" means the value of a
  filter rather than a widget's `State`.
- **`*_controller.dart`** — a `ChangeNotifier` that owns business state for a
  single feature and exposes it to widgets via `Provider`/`ListenableBuilder`.
  Lives longer than any single `State`. No `BuildContext` inside; widgets pass
  in what's needed.
- **`*_provider.dart`** — a `ChangeNotifier` that owns *app-wide* state and
  lives in `features/shared/providers/` (e.g. `auth_provider.dart`,
  `languages_provider.dart`). Same mechanics as a controller; the suffix marks
  the wider scope. Do not use it for feature-scoped state.
- **`*_coordinator.dart`** — a sibling helper (usually a `part of` file) that
  orchestrates lifecycle wiring for a `_State` or controller (auth listeners,
  language-switch sequencing, push-notification routing). Coordinators do not
  own persistent state — they read/write fields on the host class. Use this
  name only when the file is purely orchestration glue.
- **`*_service.dart`** — the data layer: talks to `ApiClient` and maps
  responses to domain models. Lives in `features/<f>/data/`. This is the only
  place network access belongs.
- **`*_store.dart`** — device-local persistence, normally over
  `SharedPreferences`. Lives in `features/<f>/data/`.
- **`*_helper.dart`** — small, mostly-stateless utilities that the
  `_State`/controller delegates to (e.g. `dictionary_screen_data_helper.dart`).
  Helpers may hold tiny caches but should not own user-facing state. Always
  singular: `*_helpers.dart` is not a separate category.
- **`*_delegate.dart`** — a Flutter-framework delegate (e.g.
  `SearchDelegate`, custom `SliverPersistentHeaderDelegate`). Don't use for
  app-level glue — use `coordinator` instead.

Do not invent suffixes. `*_manager`, `*_handlers`, and plural `*_helpers` are
banned; when in doubt prefer a `coordinator` (orchestration), `helper`
(stateless utility), or `controller` (persistent state).

## Flutter layering

`presentation/` -> `domain/` <- `data/`. Concretely:

- **`domain/`** holds models and pure logic. It imports neither `data/` nor
  `presentation/`, and never Flutter UI. A model shared by a service and a
  widget belongs here — not inside the service file that happens to parse it.
- **`data/`** may import `domain/` only. It must not import `presentation/` or
  build widgets. Platform shims that return a `Widget` live in
  `presentation/`.
- **`presentation/`** must not construct `ApiClient` directly; call a
  `*_service.dart` (ideally via the feature's controller) instead.
- Feature code lives under `data/`, `domain/`, or `presentation/`. Do not add
  sibling `utils/` directories; pure logic is `domain/`.

## Code-organization rules

- Target ≤ 800 lines per Dart file. Split large `_State`/controller files via
  `part`/`part of` into role-named siblings (see existing
  `learn_controller_audio_helper.dart`, `learn_controller_filters.dart`, etc.).
- When a part extension calls `setState`, route the call through a
  `_mutate*State(VoidCallback)` helper on the host class so the part stays
  free of `invalid_use_of_protected_member` warnings.
- Keep `part of` chains shallow. If a part file is < ~30 lines and has a
  single caller, inline it into the host instead.

## Account

Sign-in, the Account tab and `DELETE /account*` follow the shared spec in
`learnfromdata/shared/account/SPEC.md`. Credential logic (Firebase sign-in,
linking, password, email) comes from the `lfd_account` package;
`AuthProvider` is its `AccountBackend` and only holds the app session. Change
behaviour in the spec and package first, not here.

The backend has only the spec endpoints for credentials: `POST /auth/firebase`,
`DELETE /account/data`, `DELETE /account`. No passwords, linking or login of
its own.

The admin lives in learnfromdata (`private/admin`, Talivo's pages under
`src/apps/talivo/`), at `private.learnfromdata.ai/admin/talivo/`. It has no login:
the learnfromdata gateway (Google sign-in) signs its calls with the admin gateway
key. Users and Ops are the shared `lfd-admin` router (`/api/v1/admin/lfd`,
`app/api/v1/endpoints/admin_lfd.py`); Talivo's own admin endpoints stay here.

## Backend

- FastAPI routers in `api/app/api/v1/endpoints/` stay thin and delegate to
  services in `api/app/services/`.
- Prefer one subpackage per service domain (see
  `api/app/services/topic_service/`) over very large single-file services.
- Models are barrel-re-exported via `api/app/models/models.py`; import from
  there in new code.
- A card's kind (`concept.kind`, `words` or `sentences`: Words or Phrases) is where it lives, not
  its format (`concept.word_type`, the part of speech; `lemma.entry_kind`). Never derive one from
  the other; a deck's kind is `topic.word_type`.
- A move never takes a card out of a deck without the app saying so first, and never names a deck
  the user cannot see (`kind_move_service.py`).
- A words deck is not a level deck: test with `is_level_deck` (`concept_service/cefr_topics.py`),
  never by `word_type` alone. Users' cards never get a level, a pack place or a shop entry.

## LLM quality

Treat [llm_config](api/app/llm_config/README.md) as a core product asset. Revisit
lemma, breakdown, theory catalog and theory card prompts and the language × POS
rules when changing models, adding languages, triaging repeated errors or planning
a refresh. Fix recurring causes upstream, add regression cases and compare
rendered prompts offline before paying for a benchmark or regenerating content.

## Script quality

[script_config](api/app/script_config/README.md) is to symbol cards what llm_config is to
generated cards: which scripts have decks, how each script's cards are made, which handwriting
model reads each language, and what to revisit when handwriting, speech or language models
improve. Read a script's `decisions` before writing or changing its decks
(`api/app/services/symbol_service/content/`).

## Course

The Course is theory cards (`app/services/course_service/`). The old Course (grammar catalogs and articles) and its tables are gone (`211_drop_old_course`).

## Media (R2)

Bytes live in Cloudflare R2; Postgres `concept.image_mtime` / `lemma.audio_mtime`
is the index. Phones load `https://media.talivo.org`. When R2 is on, do not
read or write `/data/assets`, glob the volume, or mount `/assets`. `/data/assets`
is unmounted from FastAPI. Contract and scaling: [`docs/media-r2.md`](docs/media-r2.md).

## Card shop

Printed card sets sold on learnfromdata.ai/talivo through Stripe Checkout: `app/services/shop/`,
`/api/v1/shop` (public, no client key) and `/api/v1/admin/shop`. Setup and how stock is held:
[`docs/card-shop.md`](docs/card-shop.md).

## Tests

- Flutter: `cd app && flutter analyze && flutter test` and `flutter test integration_test/` (CI uses `flutter analyze --no-fatal-infos` until info-level lint debt is cleared)
- API: `cd api && pytest tests/ -v`
- CI runs both; do not push if either is red on your machine. `make api-test` enforces the same coverage floor as CI.
- `make hooks` once per clone: every `git push` then checks file sizes and lint as CI runs them (`make prepush`; `make lint-fix` sorts the imports; learnfromdata `shared/ci/SPEC.md`). The tests are yours to run: `make api-test` before pushing API changes.

## Release

`make release` tags what `main` holds on GitHub with the next version and build number and pushes the tag (nothing is committed; `version:` in `app/pubspec.yaml` is only a floor); the tag makes GitHub Actions build both apps and release them: Android to everyone at once, iOS submitted for review and released when approved. `make release beta` tags `development` and goes to TestFlight and Play internal testing only; `minor` and `major` pick the version part; `ios` or `android` releases to that store only. Write the "What's new" text in `store/release_notes.txt` before releasing. Work lands on `development`. Pushes to it never release by themselves, and never reach the backend users talk to: Railway's production environment deploys `main`, which `make promote` moves to `development` after running its CI there and waiting for green (CI runs nightly, not on each push: test before you push) (`make promote status`: what's waiting; `make rollback SHA=<commit>`). Promote the backend before releasing an app that needs it. Railway's **staging** environment deploys `development` (https://fastapi-backend-staging-49338b0c.up.railway.app): its own Postgres, a copy of production made by `make staging-refresh` (then `api/scripts/staging_scrub.sql`), media on its own disk instead of the R2 bucket, Sentry environment `staging`, the API asleep when idle. `make run-app` debugs against staging, `make run-app-prod` against production; `make phone` and `make release beta` (TestFlight, Play internal testing) build against staging too, so you and the testers try `development`; `make phone-prod`, `make release`, `make ios` and `make android` build against production.

`make phone` puts a release build of this checkout (against staging) on the connected phone, `make phone-prod` one of `main` (against production, what users have); `make ios` and `make android` build for the stores locally. All of it runs the shared module in learnfromdata (`shared/deploy/`, see its README), which needs this repo checked out next to `learnfromdata`. Build-time keys live in `app/.dart_defines.json` (gitignored); `app/.dart_defines.json.example` lists them, and CI gets them from the `DART_DEFINES` secret. Don't add per-app build, run or release scripts. The handwriting reader of the Symbols lessons (Google ML Kit, `google_mlkit_digital_ink_recognition`) ships no Apple Silicon simulator build, so the iOS simulator build is Intel-only: run it on an iOS 18 simulator (Rosetta), not on iOS 26 ones, or on a phone; iOS 15.5 is the minimum because of it.
