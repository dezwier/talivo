# Refactor Hotspot Inventory

This inventory ranks the top code hotspots across backend, Flutter app, and admin web.

Scoring heuristic used: `line_count + 8 * import_count + 2 * function_like_count`.
Generated files and tests are excluded.

## Completed extractions

| Item | Status |
|------|--------|
| `api/app/api/v1/endpoints/user_lemma_stats.py` | Done (~200 lines; query logic in `user_lemma_stats_service/`) |
| Service-layer `HTTPException` | Done — 33 raises across 9 services now raise `app.core.exceptions` domain errors; the existing `TalivoException` handler maps them to the same status codes |
| `api/app/api/v1/endpoints/auth_shared.py` | Done — moved to `services/auth_service/` (`responses`, `accounts`, `payloads`, `providers`), so endpoints no longer import helpers from sibling endpoints |
| `api/app/api/v1/endpoints/user_relationships.py` | Done (343 → 119 lines; `services/user_relationship_service/`) |
| `api/app/api/v1/endpoints/topics_sharing.py` | Done (343 → 75 lines; `topic_service/sharing.py`) |
| `api/app/api/v1/endpoints/topics_write.py` | Done (205 → 45 lines; `topic_service/write.py`) |
| `api/app/api/v1/endpoints/auth_profile.py` | Done (416 → 138 lines; `auth_service/profile.py`) |
| `api/app/api/v1/endpoints/auth_linking.py` | Done (264 → 52 lines; `auth_service/linking.py`) |
| `api/app/schemas/admin.py` | Done — 525-line, 55-class module split into `schemas/admin/` by domain, with a re-exporting barrel so importers are unchanged |
| `api/app/crons/` shared helpers | Done — `crons/lib/` now owns `db_target_line`, `exec_rows_with_retry`, `language_name`; 7 jobs deduped (net −141 lines) |

## Current Baseline Hotspots

The line-count numbers that used to be listed here went stale quickly and are no
longer maintained by hand. `scripts/check_hotspots.py` is now the source of
truth: it applies a size cap per area (Dart 800, Python 600, TypeScript 600,
combined Dart `part` library 1200) across all covered files, and records current
violators with their exact line counts in `scripts/hotspot_allowlist.json`.

To see the live list of hotspots and their sizes:

```bash
make hotspot-check          # fails if any allowlisted file grows
cat scripts/hotspot_allowlist.json
```

Growth of an allowlisted file fails CI, so reductions are permanent. After a
split lands, run `make hotspot-baseline` to re-record the new counts. An entry
whose file drops back under its cap fails the check until the entry is deleted,
which keeps the allowlist from accumulating obsolete rows.

`part` libraries are discovered by parsing `part '...';` directives, so a new
part file is counted automatically rather than needing to be added to a list.

## Top 10 Hotspots

| Rank | File | Area owner | Why it is hot | First refactor cut |
|---|---|---|---|---|
| 1 | `app/lib/src/features/dictionary/presentation/widgets/common/dictionary_item.dart` (+ parts, ~3976 combined) | App (`dictionary`) | Largest combined widget library; hard to navigate via `part of`. | Continue extracting stateless face/section widgets into `dictionary_item/` siblings; shrink parts to ≤5. |
| 2 | `api/app/services/user_lemma_stats_service/summary.py` | API (`stats`) | ~640 lines: SQL strategies, Leitner, DTO mapping mixed. | Split into `summary_queries.py`, `summary_leitner.py`, `summary_response.py`. |
| 3 | `app/lib/src/features/shared/providers/auth_provider.dart` | App (`shared`) | ~706 lines: auth session + profile/language bootstrap. | Split into session + bootstrap controllers; thin facade. |
| 4 | `app/lib/src/features/learn/presentation/widgets/exercises/close_exercise_widget.dart` | App (`learn`) | High line count with multiple exercise states in one file. | Split into state coordinator + per-variant exercise widgets. |
| 5 | `admin-web/src/features/learn/LearnTab.tsx` | Admin web (`learn tab`) | ~775 lines; data loading and rendering mixed. | `hooks/useLearnAnalytics.ts` + `LearnTabCharts.tsx` / `LearnTabTables.tsx`. |
| 6 | `api/app/api/v1/endpoints/lemma.py` | API (`lemma`) | ~500 lines; create/update/delete still inline. | `lemma_mutation_service.py` + extend `lemma_endpoint_service.py`. |
| 7 | `api/app/services/image_service.py` | API (`images`) | ~636 lines monolith. | Extract prompting/generation slices (partial split exists). |
| 8 | `app/lib/src/features/community/presentation/widgets/language_learners_tab.dart` | App (`community`) | Very large widget with many responsibilities. | Extract list filtering, pagination, row rendering. |
| 9 | `app/lib/src/features/learn/presentation/screens/learn_screen.dart` (+ parts, ~1882 combined) | App (`learn`) | Large combined screen library. | Same pattern as `dictionary_item`: sibling widgets over new parts. |
| 10 | `api/app/services/dictionary_service.py` | API (`dictionary`) | ~602 lines monolith. | Domain subpackage after lemma/stats patterns land. |

## Secondary Hotspots to Track Next

- `app/lib/src/features/create/presentation/controllers/create_concept_controller.dart`
- `app/lib/src/features/dictionary/presentation/screens/dictionary_screen_state.dart`
- `app/lib/src/features/learn/presentation/screens/learn_screen_state.dart`
- `api/app/services/lesson_generation_service.py`
- `api/app/services/filter_service.py`
- `api/tests/test_lessons.py` (~1059 lines — split by scenario)

## Immediate Refactor Targets (current wave)

1. `user_lemma_stats_service/summary.py` — query/leitner/response split
2. `lemma.py` — thin router via `lemma_mutation_service`
3. `dictionary_item` library — importable sibling widgets
4. `auth_provider.dart` — session + bootstrap decomposition
5. `LearnTab.tsx` — hooks + presentational children

Current extraction direction:

- Move reusable query/normalization logic into service or contract helpers first.
- Keep endpoint/tab contracts unchanged while reducing file-local orchestration.
- Prefer normal imports over new `part` files when splitting for LLM navigability.

The ranked table above is a point-in-time snapshot and some entries are already
done (for example `LearnTab.tsx` and `auth_provider.dart` have since been
split). Check `scripts/hotspot_allowlist.json` for what is actually still over
budget before picking up work from this list.

## Deferred

| Item | Why defer |
|------|-----------|
| `auth_login.py` service extraction | Five of its raises use a **dict-shaped** `detail` (`provider_disconnected`, `google_account_not_linked`, `apple_account_not_linked`, `account_not_found`). `profile_screen.dart` branches on `detail['code']` to choose the sign-up vs. link flow, and the domain-exception handler would stringify the dict. Needs a structured-error type plus a handler that emits the body unchanged before this file can move. |
| `services/lemma_*` → `services/lemma_service/` package | 11 modules, ~2,600 lines, and ~67 import sites (`lemma_script_service` alone has 30 importers). The submodules already import each other, so a package barrel needs direct submodule imports to avoid cycles. Worth doing as its own PR rather than as a tail-end change — a half-migrated package is worse than none. |
| `models/grammar_catalog.py::catalog_has_article` → service | The audit flagged this as a business rule on a persistence model, but `grammar_catalog_service/helpers.py` already imports `user_grammar_service`, which imports `catalog_has_article` — moving it there is a direct import cycle. It is a one-line predicate over the model's own `text` column, so the model is both the correct and the dependency-safe home. |
| Duplicate `AdminCronJobType` / `AdminCronRunStatus` | Defined in both `schemas/admin/cron_runs.py` and `services/admin_cron_run_service.py`. Pre-existing; unifying touches the service's public type surface. |
| Match exercise unification (6 symmetric widgets) | High regression surface |
| `topicId` deprecation removal | API/client contract change |
| `features/shared/presentation/` for cross-feature drawers | Touches many features; after dictionary_item |
| CEFR `words_A*.txt` wiring | Product decision, offline script data only |

## Notes

- Ownership is assigned by domain directory until a formal `CODEOWNERS` file exists.
- This document is intended to drive incremental extraction PRs with no behavior change.
- Run `make hotspot-check` after each extraction, then `make hotspot-baseline` to
  record the reduction.
