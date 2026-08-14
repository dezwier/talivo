# Refactor Hotspot Inventory

This inventory ranks the top code hotspots across backend, Flutter app, and admin web.

Scoring heuristic used: `line_count + 8 * import_count + 2 * function_like_count`.
Generated files and tests are excluded.

## Completed extractions

| Item | Status |
|------|--------|
| `api/app/api/v1/endpoints/user_lemma_stats.py` | Done (~200 lines; query logic in `user_lemma_stats_service/`) |
| `api/app/api/v1/endpoints/auth_login.py` + `auth_linking.py` | Partially done (`auth_shared.py`, `auth_login_service.py`) |

## Current Baseline Hotspots (May 2026)

The `scripts/check_hotspots.py` guard now tracks both single-file and combined-library hotspots.

### Combined library guards

| Library | Combined lines | Guard max |
|---|---:|---:|
| `dictionary_item_library` | ~4006 | 4100 |
| `learn_screen_library` | ~1859 | 1950 |

### Large file guards

| File | Current lines (approx.) | Guard max |
|---|---:|---:|
| `api/app/api/v1/endpoints/admin.py` | ~939 | 1200 |
| `api/app/services/admin_cron_run_service.py` | ~657 | 980 |
| `api/app/services/image_service.py` | ~791 | 850 |
| `app/lib/src/features/dictionary/presentation/controllers/dictionary_controller.dart` | ~849 | 900 |
| `app/lib/src/features/learn/presentation/widgets/grammar_catalog/learn_micro_articles_section.dart` | ~841 | 900 |
| `app/lib/src/features/learn/presentation/screens/learn_screen_state.dart` | ~702 | 1200 |
| `app/lib/src/features/dictionary/presentation/screens/dictionary_screen_state.dart` | ~681 | 900 |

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

## Deferred

| Item | Why defer |
|------|-----------|
| Match exercise unification (6 symmetric widgets) | High regression surface |
| `topicId` deprecation removal | API/client contract change |
| `features/shared/presentation/` for cross-feature drawers | Touches many features; after dictionary_item |
| CEFR `words_A*.txt` wiring | Product decision, offline script data only |

## Notes

- Ownership is assigned by domain directory until a formal `CODEOWNERS` file exists.
- This document is intended to drive incremental extraction PRs with no behavior change.
- Run `make hotspot-check` after each extraction; ratchet thresholds down only after splits land.
