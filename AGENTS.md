# AGENTS.md

Guidance for AI agents and humans working in this repo. Keep this file short
and stable; expand `docs/` for deep-dive material.

## Vocabulary: when to use what name

Flutter side. The codebase uses several overlapping suffixes; pick the one
that matches the role and avoid inventing new variants.

- **`*_state.dart`** — the `State<T>` half of a `StatefulWidget` (e.g.
  `dictionary_screen_state.dart`). Owns `initState`/`dispose`, calls
  `setState`, holds widget-lifetime fields. One per `StatefulWidget`. Note:
  a few legacy "filter state" plain classes also use this suffix (e.g.
  `profile_filter.dart` with class `ProfileFilter`); avoid extending that pattern.
- **`*_controller.dart`** — a `ChangeNotifier` that owns business state for a
  feature and exposes it to widgets via `Provider`/`ListenableBuilder`. Lives
  longer than any single `State`. No `BuildContext` inside; widgets pass in
  what's needed.
- **`*_coordinator.dart`** — a sibling helper (usually a `part of` file) that
  orchestrates lifecycle wiring for a `_State` or controller (auth listeners,
  language-switch sequencing, push-notification routing). Coordinators do not
  own persistent state — they read/write fields on the host class. Use this
  name only when the file is purely orchestration glue.
- **`*_helper.dart`** — small, mostly-stateless utilities that the
  `_State`/controller delegates to (e.g. `dictionary_screen_data_helper.dart`).
  Helpers may hold tiny caches but should not own user-facing state.
- **`*_delegate.dart`** — a Flutter-framework delegate (e.g.
  `SearchDelegate`, custom `SliverPersistentHeaderDelegate`). Don't use for
  app-level glue — use `coordinator` instead.

When in doubt, prefer a `coordinator` (orchestration), `helper` (stateless
utility), or `controller` (persistent state) over inventing a new suffix.

## Code-organization rules

- Target ≤ 800 lines per Dart file. Split large `_State`/controller files via
  `part`/`part of` into role-named siblings (see existing
  `learn_controller_audio.dart`, `grammar_catalog_tab_cache.dart`, etc.).
- When a part extension calls `setState`, route the call through a
  `_mutate*State(VoidCallback)` helper on the host class so the part stays
  free of `invalid_use_of_protected_member` warnings.
- Keep `part of` chains shallow. If a part file is < ~30 lines and has a
  single caller, inline it into the host instead.

## Backend

- FastAPI routers in `api/app/api/v1/endpoints/` stay thin and delegate to
  services in `api/app/services/`.
- Prefer one subpackage per service domain (see
  `api/app/services/topic_service/`) over very large single-file services.
- Models are barrel-re-exported via `api/app/models/models.py`; import from
  there in new code.

## Media (R2)

Bytes live in Cloudflare R2; Postgres `concept.image_mtime` / `lemma.audio_mtime`
is the index. Phones load `https://media.talivo.org`. When R2 is on, do not
read or write `/data/assets`, glob the volume, or mount `/assets`. Do not add
a second API replica until that volume is unmounted. Contract and scaling:
[`docs/media-r2.md`](docs/media-r2.md).

## Tests

- Flutter: `cd app && flutter analyze && flutter test` and `flutter test integration_test/` (CI uses `flutter analyze --no-fatal-infos` until info-level lint debt is cleared)
- Admin web: `cd admin-web && npm test`
- API: `cd api && pytest tests/ -v`
- CI runs both; do not push if either is red on your machine. `make api-test` enforces the same coverage floor as CI.
