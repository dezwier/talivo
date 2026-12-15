# Cron jobs

Scheduled jobs for Talivo. Railway starts one process on a cron tick; the shared lfd-jobs scheduler runs every job that is due (latest scheduled time after its last start, at most a day back), so late starts and missed ticks never skip or double a run. `python -m app.crons.runner --list` shows what is due.

All commands below are from the `api/` directory, with the venv active and `api/.env` loaded (`DATABASE_URL`, `OPENAI_API_KEY`, Firebase, R2 as needed).

```bash
cd api
source venv/bin/activate   # or: .venv/bin/activate
```

`--help` on any module lists flags:

```bash
python -m app.crons.runner --help
python -m app.crons.jobs.lemma_prefill --help
```

## Unified runner (preferred)

Production and the usual local path. Schedules and params come from [`crons.yaml`](crons.yaml), then the admin's settings (lfd-jobs, table `lfd_cron_settings`, one row per job that differs), edited per job under Ops in the shared admin (private.learnfromdata.ai/admin/talivo/).

```bash
# Run every enabled job whose UTC schedule matches this 15-minute tick
python -m app.crons.runner

# Run one job once (ignores schedule; still uses YAML/DB params)
python -m app.crons.runner --job notifications
python -m app.crons.runner --job trophies
python -m app.crons.runner --job image_prefill
python -m app.crons.runner --job lemma_prefill
python -m app.crons.runner --job lemma_breakdown_prefill
python -m app.crons.runner --job grammar_import
python -m app.crons.runner --job grammar_catalog
python -m app.crons.runner --job grammar_articles
python -m app.crons.runner --job grammar_article_quiz
python -m app.crons.runner --job grammar_tag_lemmas
```

`--job` still runs a job that is `enabled: false` in YAML. Use it to debug or to fire a disabled weekly job by hand.

Optional overlay file: set `CRON_CONFIG_PATH=/path/to/overlay.yaml` (deep-merged onto `crons.yaml` before the DB overlay).

## Direct job CLIs

Use these when you need flags that are not in `crons.yaml` (dry-run, language filter, backfill, etc.). They talk to the same DB as the API.

### Notifications

Cards-due (9→10 transition) and daily reminder. No extra flags.

```bash
python -m app.crons.jobs.notifications
```

### Trophies

Awards closed week/month/year leaderboard trophies. Default is calendar-gated (week on Monday, month on the 1st, year on Jan 1).

```bash
python -m app.crons.jobs.trophies
python -m app.crons.jobs.trophies --week
python -m app.crons.jobs.trophies --month
python -m app.crons.jobs.trophies --year

# Missed week: YYYY-MM-DD is the Monday that started that week
python -m app.crons.jobs.trophies --period-start 2025-02-24 --week

# Historical backfill (clears existing trophies first; skips push)
python -m app.crons.jobs.trophies --since 2025-01-01
```

### What the prefills make, and in which order

The three prefills (image, lemma, grammar breakdown) and the admin's Cards tab generate buttons
share one work list: `app/services/admin_cards/candidates.py` lists what the current model has not
made yet under the filters (the job's `topics` and `languages` params, or the tab's sidebar), only
in languages (lemmas) or language pairs (cards) some user has as native or learning language (the
jobs always; the tab while "Only languages with users" is ticked);
`app/services/admin_cards/priority.py` orders it:

1. concepts on a public topic first;
2. the lower level first: A1.1 before A1.2 before A2 (with a topic filter, only its topics count);
3. missing before made by an older model;
4. missing: languages or pairs with more users first; older: the oldest model first, then more users.
5. languages or pairs tied on all of that take turns: one each, then the next each.

A run makes them in that order until `max_items` succeeded. Each run's note in Ops lists what it
made per language (pair), new or for a newer model.

### Image prefill

Generate the current image model's version of concept images that lack one to **Cloudflare R2** (a `concept_image` row per concept and model; older models' versions stay, so this is also the rerun tool for a new image model). Requires R2 keys and `boto3` (`pip install -r requirements.txt`). There is no local volume, `ASSETS_PATH`, or Railway SSH path.

`railway run` injects production env but still uses **local Python**; platform config is read from Postgres.

```bash
python -m app.crons.jobs.image_prefill --dry-run --topics "A1.1 Vocab"
python -m app.crons.jobs.image_prefill --topics "A1 Vocab.*" --max-items 20
railway run python -m app.crons.jobs.image_prefill --topics "A2 Vocab.*" --max-items 20
```

### Lemma prefill

Generate the lemmas the current text model has not made (LLM). Default `--max-items` is 100. Every generated lemma is
also kept as the version of the model that made it (`lemma_version`, one row per lemma and
model; see `app/services/lemma_service/versions.py`).

A lemma counts as missing when it has no version of the current text model (`OPENAI_MODEL`) too:
an AI-made lemma without one gets that version only, next to its rows (lemma id, user progress,
audio and grammar breakdowns stay; older models' versions stay as the fallback). A new model is
therefore filled like any missing lemma, with no separate rerun; a lemma a person typed (no
version at all) is never redone. Users on "newest" see the new versions once the model is at the
top of the admin's `ai_text_models` list. Cards go 25 per model call, four calls at once.

```bash
python -m app.crons.jobs.lemma_prefill
python -m app.crons.jobs.lemma_prefill --dry-run
python -m app.crons.jobs.lemma_prefill --max-items 20 --languages nl ja
python -m app.crons.jobs.lemma_prefill --topics 12 "A1 Vocab"
```

### Grammar breakdown prefill

Make the current text model's `grammar_breakdown` for lemmas whose text it wrote, per explanation
language some user with that lemma language has as native language.

```bash
python -m app.crons.jobs.grammar_breakdown_prefill --dry-run
python -m app.crons.jobs.grammar_breakdown_prefill --max-items 20 --languages nl
python -m app.crons.jobs.grammar_breakdown_prefill --topics "A1 Vocab.*"
```

### Grammar import

Load `api/assets/yaml/grammar_catalog/{native}-{learning}.yaml` into `grammar_catalog`
(one file per native–learning pair, e.g. `en-it.yaml`).

Each feature is `name: { description, example, cefr }`. `description` is native-language
text about that feature of the learning language (the current `en-*.yaml` files already
have English descriptions; use those).

A later catalog-generation cron (`grammar_catalog`) calls the same
`upsert_catalog_for_pair` helper rather than writing rows itself.

```bash
python -m app.crons.jobs.grammar_import
python -m app.crons.jobs.grammar_import --pairs en-it nl-it
python -m app.crons.jobs.grammar_import --learning it
python -m app.crons.jobs.grammar_import --overwrite --pairs en-it
```

`--overwrite` deletes existing catalog rows for that pair **and the current
Article model** (articles, lemma tags, and user article progress). Older-model
generations are left intact. Default is upsert + sync step order into the
current model.

### Grammar catalog (generate)

Ask the LLM for a ~100-lesson catalog of learning language T, written for speakers of native language N.
Writes `api/assets/yaml/grammar_catalog/{native}-{learning}.yaml` and upserts `grammar_catalog`
via the same helper as import.

Each lesson is `name: { description, example, cefr }`. `description` is native-language
text about that feature of the learning language. Names use dotted categories
(`phonology`, `orthography`, `morphology`, `syntax`, `lexicon_semantics`, `pragmatics`, `discourse`).

A pair may be given (`--pairs nl-it` or `--native nl --learning it`). With no pair
filter, the job walks user language pairs, busiest first (most users with that
native–learning pair). Skip/overwrite is per **pair + catalog generation label**:
existing rows for that model are left alone unless `--overwrite` (which deletes
only that generation’s articles, lemma tags, questions, and user progress).
Older-model catalog rows are never deleted. YAML is the latest snapshot and is
rewritten when a new generation is made. Later hours fill articles and quizzes
on the **latest catalog generation**.
Each run generates at most 1 catalog (`--max`; `0` = unlimited). Local runs write
a file you can commit; a Railway container filesystem is ephemeral, so the DB
upsert is what production keeps.

Scheduled daily at 02:00 UTC (max 1 catalog), after `lemma_prefill` and before
`grammar_articles`.

```bash
python -m app.crons.jobs.grammar_catalog --pairs nl-it
python -m app.crons.jobs.grammar_catalog --max 1
python -m app.crons.jobs.grammar_catalog --native nl --learning it --dry-run
python -m app.crons.jobs.grammar_catalog --overwrite --pairs nl-it --count 100
python -m app.crons.runner --job grammar_catalog
```

All LLM calls go to OpenAI through lfd-llm (`OPENAI_MODEL`, default: lfd-llm's) and
are recorded per call in `lfd_llm_usage`. `grammar_catalog.model` is the catalog
**generation label** (`gemini-2.5-pro`, the model that made the first catalogs);
it stays put when the LLM changes, so existing catalogs are not regenerated.
`--model` on these jobs selects a generation label, not an LLM.

### Grammar articles

Generate one localized grammar article (lesson) per catalog row, with the current text model
(`OPENAI_MODEL`). Default queue is the **latest catalog generation** per pair (`--model`
targets one generation). N and T come from the catalog pair. The work list is
`app/services/grammar_catalog_service/guide_queue.py`, which the admin's Guides tab buttons
("Generate lessons", and ▶ per pair and level) use too: rows without the current model's
article, only in pair+CEFR combos with users or reads (users at that level or any later level
on the pair: an A2 learner also counts for A1; A1 of a pair with users comes up before anyone
has read). Order: earlier CEFR first (A1 before A2), then missing before an older model's
(the oldest model first), then more users, then more reads; pairs tied on all of that take
turns; within a pair, by step. So a new `OPENAI_MODEL` gets its articles after the missing
ones, while users keep reading the older version. `--overwrite` also rewrites rows that have
the current model's article. The scheduled job writes at most 20 articles; the CLI default
`--max` is 50 (`0` = unlimited). Scheduled daily at 03:00 UTC (max 20), after
`grammar_catalog`.

Every article is kept as the version of the text model that wrote it (`grammar_article`,
one row per catalog row and model; see
`app/services/grammar_catalog_service/article_versions.py`); the catalog row's article
columns mirror the newest version. A user reads their text model's version, else the next
one down the admin's `ai_text_models` list. Writing replaces only the writing model's
version: other models' articles and quizzes, and the answers on them, stay. `--overwrite`
rewrites the current model's version and drops that model's quiz.

```bash
python -m app.crons.jobs.grammar_articles
python -m app.crons.jobs.grammar_articles --pairs en-it --max 10
python -m app.crons.jobs.grammar_articles --max 10
python -m app.crons.jobs.grammar_articles --pairs en-it --max-features 5 --max 10
python -m app.crons.jobs.grammar_articles --model gemini-3.1-pro-preview --pairs en-it  # a generation label
python -m app.crons.jobs.grammar_articles --overwrite --learning it
```

### Grammar article quiz

Generate a question bank onto `grammar_question` for catalog rows that already
have article text.
Default queue is the latest catalog generation per pair (`--model` targets one
generation). Questions test what the article taught, but must be standalone
(no "what does the article say") so they can be reused later without the article
on screen. Each question is tagged `kind` `theory` (recall the rule) or
`practice` (apply it with a fresh example). A quiz belongs to one article version: the
current text model's when the row has one, else the version a "newest" user reads; it is
made from that article's text, its questions carry `llm_model` = the version's model, and
its weight is `grammar_article.quiz_weight` (`none` / `light` /
`standard` / `heavy`; `NULL` means the cron has not run for that version). So the
default run also fills the quizzes of the articles a new text model added, and
never touches other models' quizzes. A user gets the quiz of their article version, else
the next quizzed version down their text model order; practice sessions draw from and
top up that same set. Vague intros get
`weight: none` and zero questions; dense chapters can get 8–12 items (25 per article at most). The app
later samples 5 questions after the article and 10 on practice nodes (theory
then practice, chapter order within each kind). The queue is `guide_queue` (the
Guides tab's "Generate quizzes" button makes the same): rows whose target version has no
quiz, in the order of the articles above (earlier CEFR, missing before an older model's,
then users and reads, pairs taking turns). Combos with 0 users and 0 reads are skipped; a row
without any article waits for its lesson. `--overwrite`
replaces that version's question set only (and the answers on it).

```bash
python -m app.crons.jobs.grammar_article_quiz
python -m app.crons.jobs.grammar_article_quiz --max 10
python -m app.crons.jobs.grammar_article_quiz --pairs en-it --max-features 5 --max 10
python -m app.crons.jobs.grammar_article_quiz --model gemini-3.1-pro-preview --pairs en-it  # a generation label
python -m app.crons.jobs.grammar_article_quiz --overwrite --learning it
```

Scheduled daily at 04:00 UTC after `grammar_articles` (max 20).

### Grammar tag lemmas

Tag sentence lemmas with catalog features for each native–learning pair (LLM).
Word lemmas are skipped. Default skips lemmas already tagged for that pair.
Feature names come from the **latest catalog model** for the pair (tags stay per `catalog_id`).

```bash
python -m app.crons.jobs.grammar_tag_lemmas
python -m app.crons.jobs.grammar_tag_lemmas --pairs en-it
python -m app.crons.jobs.grammar_tag_lemmas --learning it
python -m app.crons.jobs.grammar_tag_lemmas --overwrite --pairs en-it
```

## Railway (production DB)

The cron service is declared in [`.railway/railway.ts`](../../../.railway/railway.ts): `python -m app.crons.runner` on `*/15`. YAML schedules are UTC. Matching uses a 15-minute catch-up window so a late container start still runs that tick once.

Ad-hoc against production (from the linked project):

```bash
railway run python -m app.crons.runner --job notifications
railway run python -m app.crons.jobs.trophies --period-start YYYY-MM-DD --week
```

From the admin's **Cards** tab: each level (concepts, lemmas, cards) has a generate button that runs `image_prefill`, `lemma_prefill` or `lemma_breakdown_prefill` on the candidates under the tab's filters (`app/services/admin_cards/candidates.py`, in the order above), up to a max, on the `worker-admin` service. Without rerun it fills what the current model has not made; with rerun it also makes again what the current model made, in its place. Progress (done / failed / total) is on the run's job row.

Run history: the admin's **Ops** page (`GET /api/v1/admin/lfd/ops`, shared lfd-admin). Rows live in `lfd_job_runs` (shared lfd-jobs) and are kept 30 days. Hover a run's bar to see its summary (what it made, per language or pair). The prefills' `topics` and `languages` params are dropdowns of checkboxes there (`param_options` in `app/api/v1/endpoints/admin_lfd.py`).

## Registry

| Job | Default in `crons.yaml` | UTC schedule |
| --- | --- | --- |
| `notifications` | enabled | every 15 min |
| `trophies` | enabled | 00:15 daily |
| `image_prefill` | disabled | Sunday 09:00 |
| `lemma_prefill` | enabled | 01:00 daily |
| `lemma_breakdown_prefill` | enabled | 06:00 daily, after lemma_prefill |
| `grammar_import` | disabled | Sunday 04:00 |
| `grammar_catalog` | enabled | 02:00 daily (max 1) |
| `grammar_articles` | enabled | 03:00 daily (max 20), after catalog |
| `grammar_article_quiz` | enabled | 04:00 daily (max 20), after articles |
| `grammar_tag_lemmas` | disabled | Sunday 05:00 |

Platform tick must stay at least as frequent as the finest job (`*/15` today). Changing a job’s schedule in YAML does not change Railway’s `cronSchedule`; keep them aligned.
