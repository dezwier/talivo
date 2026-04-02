/// Layering guide for code under `lib/src`.
///
/// **core/** — Infrastructure only: HTTP client, image helpers. No feature or product
/// vocabulary; callers live in features or shared.
///
/// **constants/**, **l10n/**, **utils/** — App-wide configuration, localization, and pure
/// helpers without UI.
///
/// **features/shared/** — Cross-cutting domain types, providers ([ChangeNotifier]s),
/// and services used by multiple features (auth, topics, notifications, etc.).
///
/// **`features/<feature>/`** — Product areas (dictionary, learn, profile, …). Larger
/// features use **data/**, **domain/**, **presentation/**; keep thin features
/// presentation-only when appropriate.
///
/// **When to add `data/` or `domain/` under a feature**
/// - Add **`data/`** when the feature talks to the network or local persistence (API
///   services, DTOs, caches) or owns serialization.
/// - Add **`domain/`** when the feature has non-trivial rules or models (entities,
///   value objects) that should not live in widgets—e.g. exercise types, card models.
/// - UI-only tabs or sheets can stay `presentation/` until those boundaries appear.
///
/// **Large screens** — Prefer **private widgets**, **`part`/`part of` libraries** for
/// related types, **top-level helpers** (pure functions in a sibling file), or
/// **helpers** (see dictionary screen helpers) over thousand-line single files.
///
/// **common_widgets/** — Reusable UI that is not owned by a single feature (e.g. app
/// shell, generic sheets). Feature-specific UI belongs under that feature’s
/// **presentation/** tree.
///
/// This library does not export symbols; it exists so the doc comment is discoverable
/// in the IDE when opening the file.
library;
