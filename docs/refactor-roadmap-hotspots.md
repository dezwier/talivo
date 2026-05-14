# Refactor Hotspot Inventory

This inventory ranks the top code hotspots across backend, Flutter app, and admin web.

Scoring heuristic used: `line_count + 8 * import_count + 2 * function_like_count`.
Generated files and tests are excluded.

## Top 10 Hotspots

| Rank | File | Area owner | Why it is hot | First refactor cut |
|---|---|---|---|---|
| 1 | `app/lib/src/features/community/presentation/widgets/language_learners_tab.dart` | App feature owner (`community`) | Very large widget with many responsibilities in one UI module. | Extract list filtering, pagination, and row rendering into focused widgets/controllers. |
| 2 | `app/lib/src/features/learn/presentation/widgets/exercises/close_exercise_widget.dart` | App feature owner (`learn`) | High line count with multiple exercise states in one file. | Split into state coordinator + per-variant exercise widgets. |
| 3 | `admin-web/src/features/learn/LearnTab.tsx` | Admin web owner (`learn tab`) | Single large React tab with data loading and rendering mixed. | Move data hooks/selectors to `hooks/` and chart/table sections to child components. |
| 4 | `api/app/services/user_service/` (e.g. `destructive.py`) | API owner (`user domain`) | User domain split into submodules; destructive flows remain sensitive. | Keep deletes/account teardown isolated; extend other slices before growing `destructive.py`. |
| 5 | `app/lib/src/features/profile/presentation/widgets/profile_topic_drawer.dart` | App feature owner (`profile`) | Heavy UI flow logic in a single drawer module. | Split sheet state and topic action handlers from presentational sections. |
| 6 | `app/lib/src/features/create/presentation/widgets/create_concept_section.dart` | App feature owner (`create`) | Large form flow and side effects in a single widget file. | Separate validation/state orchestration from UI sections. |
| 7 | `api/app/services/concept_service/` (e.g. `crud.py`) | API owner (`concept domain`) | Concept domain lives in a package (`crud`, `deletion`, `quotas`, …). | Prefer new helpers in focused modules over inflating `crud.py`. |
| 8 | `app/lib/src/features/learn/presentation/widgets/grammar_catalog/grammar_catalog_tab.dart` | App feature owner (`learn`) | Mixed tab orchestration, state transitions, and rendering concerns. | Extract data-coordinator and feature sections into focused widgets. |
| 9 | `api/app/api/v1/endpoints/user_lemma_stats.py` | API owner (`stats endpoints`) | Very large endpoint module suggests orchestration + domain logic mixing. | Keep router thin; move heavy query/aggregation logic into service-level use cases. |
| 10 | `api/app/api/v1/endpoints/lemma.py` | API owner (`lemma endpoints`) | Endpoint file carries broad behavior and transport concerns. | Introduce endpoint-local handlers that delegate to dedicated service units. |

## Secondary Hotspots to Track Next

- `app/lib/src/features/create/presentation/controllers/create_concept_controller.dart`
- `app/lib/src/features/dictionary/presentation/screens/dictionary_screen_state.dart`
- `app/lib/src/features/learn/presentation/screens/learn_screen_state.dart`
- `api/app/services/admin_analytics_service.py`
- `api/app/services/image_service.py`

## Immediate Refactor Targets (Validated)

These targets are now prioritized because they combine high churn and mixed responsibilities:

1. `api/app/api/v1/endpoints/user_lemma_stats.py` (query orchestration in endpoint)
2. `api/app/api/v1/endpoints/auth_login.py` + `auth_linking.py` (duplicated OAuth normalization)
3. `admin-web/src/features/learn/LearnTab.tsx` (large tab with inline endpoint/query construction)

Current extraction direction:
- Move reusable query/normalization logic into service or contract helpers first.
- Keep endpoint/tab contracts unchanged while reducing file-local orchestration.

## Notes

- Ownership is assigned by domain directory until a formal `CODEOWNERS` file exists.
- This document is intended to drive incremental extraction PRs with no behavior change.
