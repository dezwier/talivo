# Adding an app UI locale

This is separate from [ADD_LANGUAGE.md](ADD_LANGUAGE.md), which covers **teaching languages** (database, API, flags for learning content). UI locales control the language of menus, settings, and in-app copy via Flutter l10n.

---

## Checklist

| Step | Where |
|------|--------|
| Full translations | `app/lib/src/l10n/app_<code>.arb` — same keys and `@` metadata as `app_en.arb` |
| App language labels | Add `settingsAppLanguage*` keys in **every** `app_*.arb` (including `app_en.arb`) |
| Supported codes | `app/lib/src/features/shared/providers/app_locale_provider.dart` → `supportedAppLanguageCodes` |
| Settings picker | `app/lib/src/features/profile/presentation/widgets/settings_app_tab.dart` → `appLanguages` list |
| Flag asset | `app/assets/languages/<code>.png` (for the settings dropdown) |
| Regenerate l10n | `cd app && flutter gen-l10n` |
| Key parity | `cd app && dart run tool/arb_key_parity_check.dart` |

---

## ARB files

- Template: `app/lib/src/l10n/app_en.arb`
- Config: `app/l10n.yaml`
- Each locale file must include:
  - `@@locale` set to the language code (e.g. `de`)
  - All message keys from English (currently ~640)
  - All `@key` placeholder metadata blocks from English
  - Localized `lang*` keys (teaching language names shown in pickers)
  - Localized `settingsAppLanguage*` keys (names of all supported **app** UI languages)

Preserve placeholders exactly: `{count}`, `{error}`, `{language}`, etc.

---

## App language picker keys

When adding UI locale `<code>`, add a string key in all ARB files:

- `settingsAppLanguage<CodeTitleCase>` — e.g. `settingsAppLanguageGerman` → `"German"` in `app_en.arb`, `"Deutsch"` in `app_de.arb`, etc.

Existing app UI codes: `en`, `nl`, `lt`, `de`, `es`, `it`, `pt`.

---

## Verification

```bash
cd app
dart run tool/arb_key_parity_check.dart
flutter gen-l10n
flutter analyze
flutter test
```

Manually: Settings → App language → switch locale and spot-check Learn, Cards, and About drawers.

---

## Optional: bulk generation

`app/tool/generate_ui_locale_arbs.py` can draft a new `app_<code>.arb` from English (machine translation + curated `lang*` names). Review output before committing; fix tone, product terms (`Premium`, `Talivo`), and Leitner terminology.
