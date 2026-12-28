# Flutter Feature Entry Map

Quick navigation map for the main Flutter product flows.

| Feature | Primary screen | Primary controller/state | Primary data service |
|---|---|---|---|
| Create cards | `app/lib/src/features/create/presentation/screens/create_screen.dart` | `app/lib/src/features/create/presentation/controllers/create_concept_controller.dart` | `app/lib/src/features/create/data/concept_service.dart` |
| Manage cards (dictionary) | `app/lib/src/features/dictionary/presentation/screens/dictionary_screen.dart` | `app/lib/src/features/dictionary/presentation/controllers/dictionary_controller.dart` | `app/lib/src/features/dictionary/data/dictionary_service.dart` |
| Learn cards | `app/lib/src/features/learn/presentation/screens/learn_screen.dart` | `app/lib/src/features/learn/presentation/controllers/learn_controller.dart` | `app/lib/src/features/learn/data/learn_service.dart` |
| Course (theory cards: goose board, card, review) | `app/lib/src/features/course/presentation/screens/course_screen.dart` | `app/lib/src/features/course/presentation/controllers/course_controller.dart` | `app/lib/src/features/course/data/course_service.dart` |
| Profile + stats | `app/lib/src/features/profile/presentation/screens/profile_screen.dart` | `app/lib/src/features/profile/presentation/controllers/profile_controller.dart` | `app/lib/src/features/profile/data/statistics_service.dart` |
| App shell/tab orchestration | `app/lib/src/app_home.dart` | `app/lib/src/app_home_state.dart` | `app/lib/src/features/shared/providers/*` |

## Subjects and kinds

The app-wide switch (`StudyMode`) has four subjects, in this order: Symbols, Words, Phrases, Rules.
Words and Phrases are the same Cards, Learn and Create screens, each given a `CardKind`
(`features/shared/domain/card_kind.dart`: `words` or `sentences`). Words shows word cards and words
decks only, Phrases sentence cards and sentences decks only; Phrases has no part-of-speech filter
and no level packs. Filter settings and cached lists are kept per kind (Words uses the unsuffixed
device keys, Phrases adds `_sentences`). Rankings, trophies and the profile's per-language stats
show Phrases on its own.

- **Create.** A card made from Words is created as a word, one from Phrases as a sentence, and the
  deck chips and new decks are of that kind. While it is generated, the backend judges which of the
  two the text is and builds the card in that format.
- **Kind suggestions.** When the verdict disagrees with the subject, a sheet asks whether to move
  the cards (`common_widgets/kind_suggestion_coordinator.dart`,
  `features/shared/providers/kind_suggestion_provider.dart`). It also appears on the next app start
  if the app was closed meanwhile.
- **Moving.** A deck's owner or an admin moves it in its edit sheet, a card's creator or an admin
  in its edit screen, after a confirmation with the counts
  (`common_widgets/kind_move_coordinator.dart`, `features/shared/data/kind_move_service.dart`).

## Supporting shared layers

- API client: `app/lib/src/core/api/api_client.dart`
- Auth session provider: `app/lib/src/features/shared/providers/auth_provider.dart`
- Topics provider: `app/lib/src/features/shared/providers/topics_provider.dart`
- Languages provider: `app/lib/src/features/shared/providers/languages_provider.dart`
- Cross-feature widgets: `app/lib/src/common_widgets/`
