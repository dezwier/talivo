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
| Loose `api/app/services/*.py` clusters | Done — related modules grouped into domain packages (`lemma_service/`, `filter_service/`, `image_service/`, `notification_service/`, …). Callers import submodules; namesake packages barrel the old public API. True singletons stay as files. |
| Match exercise unification | Done — six ~2.3k-line layout widgets collapsed into `MatchExerciseWidget` + `MatchExerciseLayout` + shared surfaces; named types remain as thin subclasses. Contract tests cover all six variants. |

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
| 7 | `api/app/services/image_service/service.py` | API (`images`) | ~636 lines monolith. | Extract prompting/generation slices (partial split exists). |
| 8 | `app/lib/src/features/community/presentation/widgets/language_learners_tab.dart` | App (`community`) | Very large widget with many responsibilities. | Extract list filtering, pagination, row rendering. |
| 9 | `app/lib/src/features/learn/presentation/screens/learn_screen.dart` (+ parts, ~1882 combined) | App (`learn`) | Large combined screen library. | Same pattern as `dictionary_item`: sibling widgets over new parts. |
| 10 | `api/app/services/dictionary_service.py` | API (`dictionary`) | ~602 lines monolith. | Domain subpackage after lemma/stats patterns land. |

## Secondary Hotspots to Track Next

- `app/lib/src/features/create/presentation/controllers/create_concept_controller.dart`
- `app/lib/src/features/dictionary/presentation/screens/dictionary_screen_state.dart`
- `app/lib/src/features/learn/presentation/screens/learn_screen_state.dart`
- `api/app/services/lesson_service/generation.py`
- `api/app/services/filter_service/queries.py`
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
| `models/grammar_catalog.py::catalog_has_article` → service | The audit flagged this as a business rule on a persistence model, but `grammar_catalog_service/helpers.py` already imports `user_grammar_service`, which imports `catalog_has_article` — moving it there is a direct import cycle. It is a one-line predicate over the model's own `text` column, so the model is both the correct and the dependency-safe home. |
| Duplicate `AdminCronJobType` / `AdminCronRunStatus` | Defined in both `schemas/admin/cron_runs.py` and `services/admin_cron_run_service.py`. Pre-existing; unifying touches the service's public type surface. |
| Match exercise unification (6 symmetric widgets) | Done — six layout widgets collapsed into `MatchExerciseWidget` + `MatchExerciseLayout`. The shared contract (option filtering, wrong answers report nothing and allow retry, recovery reports `failed` with `Wrong answer selected first`, correct answers complete after the layout's delay) is pinned in `test/features/learn/match_exercise_contract_test.dart` across all six variants. |
| `dictionary_item` (3,328) and `learn_screen` (2,008) part libraries | Both are within the 1,200-line part-library budget only via the allowlist. Decomposing them needs widget-level characterization tests first; `test/support/` now provides the harness (`pumpLocalizedApp`, `conceptCardProviders`, `findRichText`) those tests need. |
| Splitting `cloze_evaluation.dart` (484) into domain + presentation | ~340 lines are pure evaluation and ~145 render `InlineSpan`/`Color`, but the UI half depends on six private helpers (`_ClozeAtom`, `_clozeLcsAtoms`, the unicode regexes). Splitting means widening that private surface, so the file moved to `learn/presentation/` whole. |
| Collapsing `cards_`/`learn_filter_sheet_prefs_store` wrappers | Flagged as duplication, but each binds a `ConceptFilterSheetPrefsScope` exactly once. Removing them would push scope selection to every call site, where a wrong scope silently resets a user's saved filters. The wrappers are a type-safe facade, not accidental duplication. |
| Routing the remaining 46 presentation→data service imports through controllers | The mechanical part is done (74 → 46 by moving misplaced models to `domain/`). What is left needs per-feature controller design, not a rename. |
| `topicId` deprecation removal | API/client contract change |
| `features/shared/presentation/` for cross-feature drawers | Touches many features; after dictionary_item |
| CEFR `words_A*.txt` wiring | Product decision, offline script data only |

## Flutter layering and naming (completed wave)

The Flutter vocabulary in [`AGENTS.md`](../AGENTS.md) had drifted because nothing
checked it. That wave is done and is now enforced by
`scripts/check_flutter_layering.py` (wired into `make lint-all` and CI beside
the hotspot guard):

- **Misplaced models were the root cause of the layering breaks.**
  `grammar_catalog_service.dart` and `grammar_breakdown_service.dart` each mixed
  API models with the service, so anything wanting a model had to import the
  data layer. Moving the models to `domain/` cut presentation→data service
  imports from 74 to 46 and removed all three `domain/`→`data/` breaks.
  `grammar_catalog_service.dart` went 588 → 337 lines and 37 → 12 importers.
- `grammar_article_quiz.dart` and `grammar_article_chapters.dart` held pure
  models under `presentation/widgets/` and were imported *by* the data layer;
  both moved to `learn/domain/`. `course_practice_filter.dart` moved too, via a
  small `domain/course_cefr.dart`.
- `data/` no longer builds widgets: the web OAuth shims moved to
  `presentation/widgets/auth/`. `chat/data/chat_interactive_keyboard.dart` keeps
  its `flutter/widgets.dart` import for the `MediaQueryData` value type — it
  declares no widget, so the guard checks for `build()`/`extends *Widget`
  rather than banning the import.
- No presentation file constructs `ApiClient` any more
  (`ConceptService.getCardSetupStatus` replaced the one direct call).
- Renames: three `*_state.dart` `StatelessWidget`s → `views/*_view.dart`; the
  invented `*_manager` → `*_helper`; four `*_helpers` → `*_helper`;
  `dictionary_screen_handlers.dart` → `dictionary_screen_action_helper.dart`;
  `learn/utils/` dissolved into `learn/domain/` and `learn/presentation/`.
- **`auth_provider.dart` was deliberately not renamed.** All ten
  `*_provider.dart` files are `ChangeNotifier`s in `features/shared/providers/`
  and all twelve `*_controller.dart` are feature-scoped, so the suffix marks
  scope rather than drift. AGENTS.md now documents that (plus `*_service` and
  `*_store`) instead of churning ~130 import sites.

Both files that were over the 800-line Dart cap are now under it —
`grammar_article_quiz_page.dart` 858 → 481 (bodies became importable siblings,
per the AGENTS.md preference) and `dictionary_controller.dart` 846 → 659 (private
load/cache internals became a `part`). Only *private* members moved into that
part: an earlier attempt moved the public delegating API too and broke
`import ... show DictionaryController`, because a `show` clause does not bring
extensions into scope. The allowlist shrank from 16 files to 14, with no Dart
file left on it.

## Notes

- Ownership is assigned by domain directory until a formal `CODEOWNERS` file exists.
- This document is intended to drive incremental extraction PRs with no behavior change.
- Run `make hotspot-check` after each extraction, then `make hotspot-baseline` to
  record the reduction.
