# Adding a new language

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
- In `upgrade()`: insert one row into `languages`: `(code: '<code>', name: '<Name>')`.
- In `downgrade()`: `DELETE FROM languages WHERE code = '<code>'`.

Example: see `063_add_hindi_language.py`.

Then run: `cd api && alembic upgrade head`

---

## 3. API code

- **Prompts:** In `api/app/services/prompt_service.py`, add `<code>: "<Name>"` to `LANGUAGE_CODE_TO_NAME`.
- **TTS (optional):** If the app should generate audio for this language, add entries in `api/app/services/audio_service.py` in:
  - `get_language_code_for_tts()` → `language_map`
  - `get_voice_name_for_language()` → `voice_map`  
  (Use Google Cloud TTS language/voice codes; if omitted, TTS falls back to English.)

---

## 4. App code

- **Flag widget:** In `app/lib/src/common_widgets/language_flag_widget.dart`, add `'<code>'` to the `_codesWithAssets` set.
- **Emoji fallback:** In `app/lib/src/utils/language_emoji.dart`, add `'<code>': '🇺🇳'` (or the right flag emoji) to `emojiMap`.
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
| Prompt name | `api/app/services/prompt_service.py` → `LANGUAGE_CODE_TO_NAME` |
| TTS (optional) | `api/app/services/audio_service.py` → `language_map`, `voice_map` |
| Flag in UI | `app/.../language_flag_widget.dart` → `_codesWithAssets` |
| Emoji fallback | `app/.../language_emoji.dart` → `emojiMap` |
| Display name | `app/.../language_display_name.dart` → new `case` + `l10n.langXy` |
| l10n strings | `app/lib/src/l10n/app_*.arb` → `"langXy": "Name"` |
| Regenerate l10n | `cd app && flutter gen-l10n` |
