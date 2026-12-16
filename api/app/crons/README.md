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
python -m app.crons.runner --job course_catalog
python -m app.crons.runner --job theory_cards
python -m app.crons.runner --job theory_images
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

### The Course: course catalog, theory cards, theory images

The Course is a deck of theory cards per native–learning pair (`app/services/course_service/`).
Three jobs make it (`course_catalog` and `theory_cards` are off, `enabled: false`, until the Course is settled; run them by hand from the admin's Course tab or the job), each on a work list the admin's Course tab buttons share (same order):

- `course_catalog` (off; 02:00, max 1 pair): plans a pair's atomic bits with the LLM, one call per CEFR
  level (A1 to C2), each told the names of the levels before; a level that fails its check is asked
  once more. The pair's next generation of `theory_card` rows is stored only when all six levels are
  in. Without `--pairs`: the user pairs without a generation, busiest first (`--older`: also those
  whose latest generation another text model made).
- `theory_cards` (off; 03:00, max 100): makes each card's front (title, key form, rule, table), its
  2–3 examples, visual and question bank, for each user pair's latest generation (and older ones
  users are pinned to): missing before made by an older model, A1 first, pairs taking turns
  (`course_service/queue.py` `card_candidates`). `--overwrite` also remakes cards the current
  model made; `--cefr A1` only those levels. The cards `--max` keeps are grouped by pair,
  generation and level in step order and made `--batch` per model call (default 10, at most 25;
  `course_service/card_generate.py` `generate_batch`, a 30-minute time-out, one request never
  resent): the valid cards of a batch are stored, each card the reply broke is asked for alone told
  its problems, one it left out alone from scratch. A batch call that fails (time-out, no JSON)
  notes all its cards failed; the job goes on. Each card made alone gets a line saying why
  (missing from the reply, or its problems); a reply with no usable card prints its top-level shape.
- `theory_images` (off; 04:30, max 100 if switched on): gives the cards with content an image from their visual
  (`queue.py` `image_candidates`); `--rerun` also redoes another model's.

Work that failed in the last week goes after all other work, in each of the three. `--max 0` makes
none.

```bash
python -m app.crons.jobs.course_catalog --pairs en-it
python -m app.crons.jobs.course_catalog --native nl --learning it --dry-run
python -m app.crons.jobs.theory_cards --pairs en-it --max 20
python -m app.crons.jobs.theory_cards --pairs en-lt --cefr A1 --batch 25 --max 25 --overwrite
python -m app.crons.jobs.theory_images --max 20
```

All LLM calls go to OpenAI through lfd-llm (`OPENAI_MODEL`, default: lfd-llm's) and are recorded
per call in `lfd_llm_usage`.

The old Course (grammar catalog, articles and their quizzes, lemma grammar tags) and its jobs are
gone; its `grammar_*` tables stay, unused, in case of a revert.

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
| `analytics_prune` | enabled | Sunday 03:30 |
| `course_catalog` | off | by hand (02:00, max 1 pair, if switched on) |
| `theory_cards` | off | by hand (03:00, max 100, if switched on), after course_catalog |
| `theory_images` | off | images are optional; made by hand from the admin's Course tab (04:30, max 100, if switched on) |

Platform tick must stay at least as frequent as the finest job (`*/15` today). Changing a job’s schedule in YAML does not change Railway’s `cronSchedule`; keep them aligned.
