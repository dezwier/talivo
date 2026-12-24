# Adding a new language

For **app UI locales** (menus and interface in German, Dutch, etc.), see [ADD_UI_LOCALE.md](ADD_UI_LOCALE.md).

You provide: **language name** (e.g. "Hindi") and **flag image** (PNG/JPEG). Use a short **code** (e.g. `hi`, `tr`) consistently everywhere.

---

## 1. Flag assets

- **App:** Save the flag as `app/assets/languages/<code>.png`  
  (e.g. `app/assets/languages/hi.png`)
- **API:** Save the same (or a copy) as `api/assets/images/languages/<code>.png`
- If the image is large, resize so the longest side is 128px (e.g. `sips -Z 128 app/assets/languages/hi.png` on macOS).

---

## 2. Database (API)

Create a new Alembic migration in `api/alembic/versions/`:

- Name: `064_add_<language>_language.py` (use next number after the latest migration).
- In `upgrade()`: insert one row into `languages`: `(code: '<code>', name: '<Name>', category: 'living'|'ancient'|'fictional')`. Living is the default; use `ancient` for historical languages and `fictional` for story languages (shown in the app as **Fantasy languages**; not auxlangs like Esperanto).
- In `downgrade()`: `DELETE FROM languages WHERE code = '<code>'`.

Example: see `063_add_hindi_language.py`.

Then run: `cd api && alembic upgrade head`

New teaching languages are **enabled for native/learning selection by default**. To hide a language from app pickers, open **Admin → Config → Languages** and uncheck it. Changes propagate to running apps within about a minute.

---

## 3. API code

- **Prompts:** Add the precise variety to [languages.yaml](../api/app/llm_config/languages.yaml). Quote codes such as `"no"` and `"on"`.
- **TTS (optional):** If the app should generate audio for this language, add entries in `api/app/services/audio_service.py` in:
  - `get_language_code_for_tts()` → `language_map`
  - `get_voice_name_for_language()` → `voice_map`  
  (Use Google Cloud TTS language/voice codes; if omitted, TTS falls back to English.)

### Word cards

Configure each target part of speech in [language_pos.yaml](../api/app/llm_config/language_pos.yaml).
Use the Lithuanian entries as examples. Each lemma call includes the rules for the English POS hints
in that chunk. Validation uses the actual translated POS. A change of category may therefore leave
optional forms empty. Unconfigured categories get a standard dictionary card.

- Set `fields` in display order and describe the same order in `forms`. The model returns a compact
  array. The API saves a named `details` object and drops incomplete groups. For Lithuanian nouns
  the two slots hold genitive singular and nominative plural, or the available genitive and a
  number marker for single-number nouns.
- Use `variants` for one related dictionary form. A variant with a `note` appears in the breakdown
  and supplies an instruction only when the selected lemma version has that variant. Other variants
  appear on the front. Reusing an existing variant kind needs no new UI label.
- For a small closed set of labels, set `choices` as in Japanese. The prompt and validator
  share that list. Use `single_words` only for scripts and forms where every character
  is alphabetic. Some scripts use separate combining marks.
- Use `language_aliases` only for varieties with identical selection rules. The target variety in
  the prompt still determines spelling and usage. Keep dialect-specific forms separate,
  as in the Palestinian and Standard Arabic entries.
- Add a prompt and validation case in [test_word_details.py](../api/tests/test_word_details.py).
  Regenerate the relevant lemmas and then their breakdowns to update existing content.

---

## 4. App code

- **Flag widget:** In `app/lib/src/common_widgets/language_flag_widget.dart`, add `'<code>'` to the `_codesWithAssets` set.
- **Display name:** In `app/lib/src/utils/language_display_name.dart`, add a `case '<code>': return l10n.langXy;` and use the l10n key you add below.

---

## 5. App translations (l10n)

Add a key `langXy` (e.g. `langHi`, `langTr`) with the language name in each ARB file:

- `app/lib/src/l10n/app_en.arb`  → `"langHi": "Hindi"`
- `app/lib/src/l10n/app_nl.arb`  → `"langHi": "Hindi"` (or Dutch translation)
- `app/lib/src/l10n/app_lt.arb`  → `"langHi": "Hindi"` (or Lithuanian translation)

Then run: `cd app && flutter gen-l10n`

---

## Checklist

| Step | Where |
|------|--------|
| Flag PNG (128px max) | `app/assets/languages/<code>.png`, `api/assets/images/languages/<code>.png` |
| DB row | New migration in `api/alembic/versions/` → `alembic upgrade head` |
| Prompt name | `api/app/llm_config/languages.yaml` |
| Symbols (a non-Latin script) | `api/app/script_config/scripts.yaml` → list the language under its script; decks in `api/app/services/symbol_service/content/` ([guide](../api/app/script_config/README.md)) |
| TTS (optional) | `api/app/services/audio_service.py` → `language_map`, `voice_map` |
| Flag in UI | `app/.../language_flag_widget.dart` → `_codesWithAssets` |
| Display name | `app/.../language_display_name.dart` → new `case` + `l10n.langXy` |
| l10n strings | `app/lib/src/l10n/app_*.arb` → `"langXy": "Name"` |
| Regenerate l10n | `cd app && flutter gen-l10n` |
| Availability (optional) | Admin → Config → Languages (enabled by default) |
