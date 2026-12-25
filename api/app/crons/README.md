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
python -m app.crons.jobs.vocab_lemma --help
```

## Staging

Railway schedules the runner only in production. In staging the cron service exits
without running any jobs. Staging also disables every schedule after loading the
YAML defaults and database settings, including after a production data refresh.
Manual admin generation runs use the separate admin worker.

## Choosing a generation model

In learnfromdata, **Config → Crons** saves a separate `generation_model` per scheduled
job. **Config → Cards** and **Config → Theory** select the writer for a manual run,
including row buttons. Manual runs keep their selection in the queue. They do not
change the schedule or the model order used for reading cards.

- A blank selection uses `OPENAI_MODEL` for text or `OPENAI_IMAGE_MODEL` for images.
- The sidebar model filter selects existing work. The selector beside Generate
  chooses the writer. Lemma and image candidates and theory counts follow that selection.
- Breakdowns fill available gaps for the default lemma version. Switching the
  writer leaves existing explanations alone. The `grammar_breakdown.model` key
  stays tied to the source version so edits invalidate the correct notes.
  `generated_by` identifies the writer. Older records fall back to their version key.
- The choices are in [generation_models.py](../services/generation_models.py).
  Update the shared price table and the admin palette when adding models.

The [A1.1 comparison](../../../docs/a11-model-comparison.md) explains why Terra
remains the default for both vocabulary jobs.

## Unified runner (preferred)

Production and the usual local path. Schedules and params come from [`crons.yaml`](crons.yaml), then the admin's settings (lfd-jobs, table `lfd_cron_settings`, one row per job that differs), edited per job under Ops in the shared admin (private.learnfromdata.ai/admin/talivo/).

```bash
# Run every enabled job whose UTC schedule matches this 15-minute tick
python -m app.crons.runner

# Run one job once (ignores schedule; still uses YAML/DB params)
python -m app.crons.runner --job notifications
python -m app.crons.runner --job trophies
python -m app.crons.runner --job vocab_image
python -m app.crons.runner --job vocab_lemma
python -m app.crons.runner --job vocab_breakdown
python -m app.crons.runner --job theory_catalog
python -m app.crons.runner --job theory_card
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
made yet under the filters (the job's `topics` and `languages` params, or the tab's sidebar).
"With users" is per language and topic: a concept counts for a language when some user who speaks
or learns it follows (or owns) one of the concept's topics, and for a language pair when a user
with that native and learning language does (`topic_users` in `admin_cards/filters.py`; new users
follow A1.1 only, so A1.2 is made for a language once one of its users adds it). Those come first
(the tab lists only those while "Only languages and topics with users" is ticked);
`app/services/admin_cards/priority.py` orders it:

The Course's theory cards follow the same idea per pair and CEFR level (`users_by_pair_level` in
`app/services/course_service/queue.py`): every user of a pair is in A1, and in a higher level once
they have one of its cards in their deck; the pair and level with the most users in that level
goes first, then the lower level. A catalog has every level, so it stays per pair.

0. a language or pair on topics its users have before what no user has;
1. with users: more of them first, counting the users of the language or pair who follow or own
   the topic (not all users of the language), before anything below;
2. concepts on a public topic first;
3. the lower level first: A1.1 before A1.2 before A2 (with a topic filter, only its topics count);
4. without users: more speakers first (a pair: of both its languages multiplied,
   `app/services/pair_rank.py`), as the admin's rows;
   missing before made by an older model; older: the oldest model first;
5. languages or pairs tied on all of that take turns: one each, then the next each.

A run makes them in that order until `max_items` succeeded. A scheduled run never makes what no
user has, also when it runs out of work (`app/crons/prefill_scope.py`). A manual run follows the
tab's filters: with "Only with users" on it makes what the cron makes, with it off the same first
and then what no user has. An ancient or fictional
language is never an explanation language (nobody's native language). Each run's note in Ops lists
what it made per language (pair), new or for a newer model.

A manual run from the admin (`stale_prompts`) also makes again the selected model's own work whose
instructions are not the latest, and lemmas typed by hand: always after what the nightly job would
make too, so a run starts with the missing and older work, on whatever pack.

The Cards tab's lemma and card charts list their rows in that order too: a row (a language or
pair; with several topics picked, a language or pair and pack) stands where its first item is in
the nightly job's work list, rows the job has nothing to make for come after, and rows no user has
last, by pack and speakers (at most 1,000 pairs of them, `pairs_left_out` counts the rest) (`order`,
`by_language_topic`, `topic_pairs` in `app/services/admin_cards/levels.py`). The tab's model and
prompt filters and prompt versions never move a row: they are the view's, for manual runs. A row's
button runs the work list under that one topic and language (pair); a concept on two picked packs
counts in both rows.

### Image prefill

Generate the current image model's version of concept images that lack one to **Cloudflare R2** (a `concept_image` row per concept and model; older models' versions stay, so this is also the rerun tool for a new image model). Requires R2 keys and `boto3` (`pip install -r requirements.txt`). There is no local volume, `ASSETS_PATH`, or Railway SSH path.

`railway run` injects production env but still uses **local Python**; platform config is read from Postgres.

```bash
python -m app.crons.jobs.vocab_image --dry-run --topics "A1.1 Vocab"
python -m app.crons.jobs.vocab_image --topics "A1 Vocab.*" --max-items 20
railway run python -m app.crons.jobs.vocab_image --topics "A2 Vocab.*" --max-items 20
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
top of the admin's `ai_text_models` list. Cards go 25 per model call, four calls at once; what a call leaves out goes again in groups of 5, then one by one.

```bash
python -m app.crons.jobs.vocab_lemma
python -m app.crons.jobs.vocab_lemma --dry-run
python -m app.crons.jobs.vocab_lemma --max-items 20 --languages nl ja
python -m app.crons.jobs.vocab_lemma --topics 12 "A1 Vocab"
```

### Grammar breakdown prefill

Make the current text model's `grammar_breakdown` for lemmas whose text it wrote, per explanation
language some user with that lemma language has as native language. Only for concepts with a lemma
in both languages: without the native one the card still waits for its translation (the lemma
prefill runs first), so its breakdown waits too. The admin's Vocab tab counts the same way.

```bash
python -m app.crons.jobs.vocab_breakdown --dry-run
python -m app.crons.jobs.vocab_breakdown --max-items 20 --languages nl
python -m app.crons.jobs.vocab_breakdown --topics "A1 Vocab.*"
```

### The Course: course catalog and theory cards

The Course is a deck of theory cards per native–learning pair (`app/services/course_service/`).
Two jobs make it (`theory_catalog` and `theory_card` are off, `enabled: false`, until the Course is settled; run them by hand from the admin's Course tab or the job), each on a work list the admin's Course tab buttons share (same order):

- `theory_catalog` (off; 03:00, max 1 pair): plans a pair's atomic bits with the LLM, one call per CEFR
  level (A1 to C2), each told the names of the levels before; a level that fails its check is asked
  once more. The pair's next generation of `theory_card` rows is stored only when all six levels are
  in. Without `--pairs`: the user pairs without a generation (`--older`: then those whose latest
  generation another text model made), each the most users first, then the most speakers of
  both languages; never a pair no user has (those only from the
  admin, by their row) (`course_service/queue.py` `catalog_pairs`).
- `theory_card` (off; 04:00, max 100): makes each card's front (title, key form, rule, table), its
  2–3 examples and question bank (no image), for each user pair's latest generation (and the
  missing cards of older ones users are pinned to; their made cards are never made again), only in the levels users are in: the pair and level with the most
  users in that level first, then A1 before A2 and up; within a level missing before made by an
  older model, then the pair with the most users, then the most speakers of both
  languages, then by step; never a level or pair no user is in (those only
  from the admin, by their row) (`course_service/queue.py` `card_candidates`); a card the current model made is never made
  again. `--cefr A1` only those levels. The cards `--max` keeps are grouped by pair,
  generation and level in step order and made `--batch` per model call (default 10, at most 25;
  `course_service/card_generate.py` `generate_batch`, a 30-minute time-out, one request never
  resent; four calls at once): the valid cards of a batch are stored, each card the reply broke is asked for alone told
  its problems, one it left out alone from scratch. A batch call that fails (time-out, no JSON)
  notes all its cards failed; the job goes on. Each card made alone gets a line saying why
  (missing from the reply, or its problems); a reply with no usable card prints its top-level shape.

Work that failed in the last week goes after all other work, in both. `--max 0` makes
none.

```bash
python -m app.crons.jobs.theory_catalog --pairs en-it
python -m app.crons.jobs.theory_catalog --native nl --learning it --dry-run
python -m app.crons.jobs.theory_card --pairs en-it --max 20
python -m app.crons.jobs.theory_card --pairs en-lt --cefr A1 --batch 25 --max 25
```

All LLM calls go to OpenAI through lfd-llm (`OPENAI_MODEL`, default: lfd-llm's) and are recorded
per call in `lfd_llm_usage`.

The old Course (grammar catalog, articles and their quizzes, lemma grammar tags), its jobs and its
tables are gone (`211_drop_old_course`).

## Railway (production DB)

The cron service is declared in [`.railway/railway.ts`](../../../.railway/railway.ts): `python -m app.crons.runner` on `*/15`. YAML schedules are UTC. Matching uses a 15-minute catch-up window so a late container start still runs that tick once.

Ad-hoc against production (from the linked project):

```bash
railway run python -m app.crons.runner --job notifications
railway run python -m app.crons.jobs.trophies --period-start YYYY-MM-DD --week
```

From the admin's **Cards** tab: each level (concepts, lemmas, cards) has a generate button that runs `vocab_image`, `vocab_lemma` or `vocab_breakdown` on the candidates under the tab's filters (`app/services/admin_cards/candidates.py`, in the order above), up to a max, on the `worker-admin` service. Without rerun it fills what the current model has not made; with rerun it also makes again what the current model made, in its place. The admin's buttons send `stale_prompts`: the current model's work whose instructions are not today's (outdated or untracked) is then listed and made again too (lemmas, breakdowns, theory cards; a theory catalog gets a new generation next to the old one, whose learners stay on it). A manual lemma run also makes again, in place, a lemma typed by hand (not a learner's own card). The nightly jobs never do either. Progress (done / failed / total) is on the run's job row.

Run history: the admin's **Ops** page (`GET /api/v1/admin/lfd/ops`, shared lfd-admin). Rows live in `lfd_job_runs` (shared lfd-jobs) and are kept 30 days. Hover a run's bar to see its summary (what it made, per language or pair). The prefills' `topics` and `languages` params are dropdowns of checkboxes there (`param_options` in `app/api/v1/endpoints/admin_lfd.py`).

## Registry

| Job | Default in `crons.yaml` | UTC schedule |
| --- | --- | --- |
| `notifications` | enabled | every 15 min |
| `trophies` | enabled | 00:15 daily |
| `vocab_image` | disabled | Sunday 09:00 |
| `vocab_lemma` | enabled | 01:00 daily |
| `vocab_breakdown` | enabled | 02:00 daily, after vocab_lemma |
| `theory_catalog` | off | by hand (03:00, max 1 pair, if switched on) |
| `theory_card` | off | by hand (04:00, max 100, if switched on), after theory_catalog |

Platform tick must stay at least as frequent as the finest job (`*/15` today). Changing a job’s schedule in YAML does not change Railway’s `cronSchedule`; keep them aligned.
