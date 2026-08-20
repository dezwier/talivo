# Flutter Feature Entry Map

Quick navigation map for the main Flutter product flows.

| Feature | Primary screen | Primary controller/state | Primary data service |
|---|---|---|---|
| Create cards | `app/lib/src/features/create/presentation/screens/create_screen.dart` | `app/lib/src/features/create/presentation/controllers/create_concept_controller.dart` | `app/lib/src/features/create/data/concept_service.dart` |
| Manage cards (dictionary) | `app/lib/src/features/dictionary/presentation/screens/dictionary_screen.dart` | `app/lib/src/features/dictionary/presentation/controllers/dictionary_controller.dart` | `app/lib/src/features/dictionary/data/dictionary_service.dart` |
| Learn cards | `app/lib/src/features/learn/presentation/screens/learn_screen.dart` | `app/lib/src/features/learn/presentation/controllers/learn_controller.dart` | `app/lib/src/features/learn/data/learn_service.dart` |
| Course (CEFR article path) | `app/lib/src/features/learn/presentation/screens/course_screen.dart` | local widget state | `app/lib/src/features/learn/data/grammar_catalog_service.dart` |
| Guide catalog (from Course) | `app/lib/src/features/learn/presentation/screens/guide_screen.dart` | local widget state | `app/lib/src/features/learn/data/grammar_catalog_service.dart` |
| Profile + stats | `app/lib/src/features/profile/presentation/screens/profile_screen.dart` | `app/lib/src/features/profile/presentation/controllers/profile_controller.dart` | `app/lib/src/features/profile/data/statistics_service.dart` |
| App shell/tab orchestration | `app/lib/src/app_home.dart` | `app/lib/src/app_home_state.dart` | `app/lib/src/features/shared/providers/*` |

## Supporting shared layers

- API client: `app/lib/src/core/api/api_client.dart`
- Auth session provider: `app/lib/src/features/shared/providers/auth_provider.dart`
- Topics provider: `app/lib/src/features/shared/providers/topics_provider.dart`
- Languages provider: `app/lib/src/features/shared/providers/languages_provider.dart`
- Cross-feature widgets: `app/lib/src/common_widgets/`
