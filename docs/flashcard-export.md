# Flashcard export (PDF)

Exports are background jobs on the server. The app asks for one, may close,
and gets a push when the PDF is ready. Past exports are listed in
Settings → App → Flashcard exports and can be opened again for 7 days.

## Flow

```
App                         API                              Worker (user queue)
 │ POST /flashcard-exports ─▶ check limits, take quota
 │                            insert flashcard_export row ─┐ same transaction
 │ ◀── 202 {id, queued}       enqueue lfd_jobs "flashcard_export" ─┘
 │                                                          load concepts (2 queries)
 │ GET /flashcard-exports      ◀── progress (stage, done/total) ── print 96 cards per part
 │   (polls every 4 s while                                   in one Chromium, fit+merge (pypdf)
 │    the sheet is open)                                      put PDF in R2, set file fields
 │ ◀── push "flashcard_export_ready" {export_id} ◀──────────  push ready (or failed)
 │ tap → exports sheet; tap the export → GET /{id}/download → signed URL (1 h) → share sheet
```

## Rows

`flashcard_export` (one per request, migration `192_flashcard_export`):

| column | meaning |
| --- | --- |
| `id` | uuid4, also the file name |
| `user_id` | owner, indexed; covered by account deletion |
| `job_id` | the `lfd_jobs` row; progress and state are read from it |
| `concept_ids`, `options` | the request, so "Export again" needs no app state |
| `card_count`, `printed_count` | asked / printed (concepts deleted meanwhile are skipped) |
| `file_key`, `file_size`, `page_count`, `finished_at` | set when the PDF is stored |
| `error` | set when the last attempt failed |
| `expires_at`, `file_deleted_at` | retention |
| `quota_log_id` | the free-tier `flashcard_export_log` row, given back on failure or cancel |

Status is derived, not stored: `queued`/`running` from the job, `ready` when
`file_key` is set and not expired, `failed` when `error` is set, `expired`
after `file_deleted_at`.

## Files

```
R2 bucket (MEDIA_BUCKET)
└── exports/flashcards/{user_id}/{export_id}.pdf     Cache-Control: private, no-store
```

- One object per export; the key comes only from the row, never from the request.
- The app never sees the key. `GET /{id}/download` checks ownership and returns a
  signed URL valid for 1 hour plus a file name
  (`talivo-flashcards-{front}-{back}-{a7|a4}[-landscape]-{date}.pdf`).
- Without a bucket (local dev, tests) files go to
  `{ASSETS_PATH or tmp}/flashcard-exports/` and `GET /{id}/file` streams them.
- The app caches the download in its temp dir under `flashcard_exports/{id}/`,
  so opening the same export again is instant; the copy goes when the export
  is no longer ready on the server, and on logout.

The bucket's public custom domain (`media.talivo.org`) serves every key.
Export keys contain two ids and a random uuid4, so they cannot be guessed,
but block `/exports/*` on that domain with a Cloudflare WAF custom rule so they
are only reachable through signed URLs.

## Limits

| limit | value | where |
| --- | --- | --- |
| cards per export | 1500 (the app sends the first 1500 of a filter) | `MAX_CARDS`, schema `max_length` |
| unfinished exports per user | 3 → 429 | `MAX_ACTIVE_PER_USER` |
| exports running at once (worker) | 2 | `USER_LIMITS` in `app/worker.py` |
| attempts per export | 2 | `max_attempts` |
| PDF kept | 7 days, then file deleted, row kept as "expired" | `RETENTION_DAYS` |
| history | 50 newest in the list; rows deleted after 180 days | `HISTORY_LIMIT` |
| free tier | existing monthly quota; A4 sheets are premium | `_take_quota` |

Measured with real Chromium: 300 A7 cards → 52.6 s, 34.5 MB, 602 pages, peak
RSS 383 MB (Chromium prints one 96-card part at a time, so memory does not grow
with the card count). 1500 cards ≈ 4–5 min and ≈ 170 MB.

## Sweep

`sweep_flashcard_exports` runs hourly on the user worker:

1. Delete files past `expires_at`, set `file_deleted_at`.
2. Unfinished exports older than 10 minutes whose job is gone or no longer
   active: mark failed, give back quota.
3. Delete rows older than 180 days (and any file left).
4. Delete files no live row points to, once they are an hour old: a delete that
   failed after its row went (a deleted export or account), or a save that
   finished just after its export was deleted.

## Deleting

| what | when | how |
| --- | --- | --- |
| the PDF in R2 | 7 days after it was made | sweep step 1 |
| the PDF in R2 | the user deletes the export | `DELETE /flashcard-exports/{id}` (also cancels a running job) |
| every PDF and row of a user | account deletion or "delete my data" | `delete_exports_for_user` in `user_service/destructive.py` |
| PDFs left behind | hourly | sweep step 4 |
| the row (card ids, options, dates) | 180 days | sweep step 3 |
| the job row (`lfd_jobs`: export id, user id, progress) | 7 days after it finished | lfd-jobs `purge` on the worker |
| the copy on the phone (temp folder) | export no longer ready, delete, logout or account switch | `FlashcardExportService.clearDownloads` |

A signed link handed out before a delete stops working with the file (the
object is gone).

## Notifications

A finished or failed export adds a row to the in-app inbox (`user_notification`,
type `flashcard_export_ready` or `flashcard_export_failed`, `flashcard_export_id`,
`batch_count` = cards) and sends a push with the unread count as the badge. Both
go out whatever the notification toggles say: the user asked for the export.

The push has `data.type` (as above) and `data.export_id`. In the foreground iOS
shows no banner (lfd-notifications turns it off app-wide): the app refreshes the
bell and the exports list; there is no snackbar, at the start or the end of an
export (the bell notification is the signal). Tapping the push or the bell row
opens the exports sheet; the PDF opens from there with a tap on the export.
Deleting an export (or the 180-day sweep) deletes its inbox rows.

## Card order

`create_export` orders the cards itself, whatever order the app asked in: a vocab pack's
words by level, pack and their number in the pack; then the cards with no number
(sentences, user decks) by their date (the photo's), old to new; then the undated, in
the order asked. Export again keeps the stored order.

Each card's front is in the learner's own language and its back in the one being
learned, whatever the request calls them: `languages_front` is the learning language
and `languages_back` the native one (the names the app sends), and `build_sides` gives
the native side first. The title card names the two in the same order.

The title card's mosaic shows the earliest cards that have a photo, the very first in
the tiles that show whole (`title_card._TILES_BY_VISIBILITY`, measured per card shape).

## The extra cards: title, guide and closing card

An export with a title card (6 cards or more) has three extra cards, built with the title
card (`title_card.py`: `back`, `guide`, `closing`):

1. The title card. Its back is an app card: a line about Talivo in the cards' native
   language, three screens of the app and a QR code.
2. The guide card (`guide_card.py`, `_guide_card_content.html`): how to practise in
   Leitner boxes. Front: the boxes and how a card moves. Back: which boxes on which day.
3. Last, the closing card. Front: a second app card (another line, the same screens in another order). Back:
   the logo with the code small under it.

The app cards (`back_card.py`, `_title_card_back_content.html`) carry a QR code to Talivo's
page (`https://learnfromdata.ai/talivo`, which links to both stores). Their text
(`introTitle`, `introTitleEnd`, `introScan`) is in the same arb files as the guide's
(`app/l10n/end_card`). The code is a file, `assets/images/brand/talivo_qr.svg` (version 3,
error correction Q, modules of 0.45 mm on the card), made once with segno; the screens
(`intro_*.jpg`) are cut from the store screenshots in learnfromdata
(`website/public/work/talivo`). Make them again when the address or the app's look changes.
No blurred shadows on these cards: Chromium prints one as a picture with a soft mask, which
phones' PDF viewers draw as a dark box.

## Page size (A7)

Chromium rounds an `80mm × 111mm` `@page` up to whole points and lays out the
page about one pixel narrower than the box, which left a thin white strip on the
right and bottom of every A7 page. The card is 1 px wider than the page and
`fit_and_merge_pdfs` crops every page to exactly 80 × 111 mm from the top left,
with `TrimBox` 3 mm in (74 × 105 mm, the A7 cut) and `BleedBox` = page.
Landscape (111 × 80 mm) is not made wider: a card wider than the page is shrunk to
fit, which left a 0.2 mm white strip along the bottom. It is 0.3 px taller instead
(1 px taller spills a blank page after every card).

## Landscape cards

`landscape` (on by default: in the app's export drawer, and for older app builds that
send no such field; Export again keeps what the export had) lays each card on its side,
105 × 74 mm: the photo is a column beside the text, on the left of a front and the
right of a back, so after the flip the two photos are back to back. Each side gets
the widest photo its text allows: `_landscape_fit.html` starts at 68% of the card
and narrows it, a step at a time, down to 42%, until the text fits with room to spare (8 mm)
and the word wraps no more than it would at 42%. When even 42% is too narrow (long
sentences), the text shrinks a step (to 78% at most) and the photo grows back as far
as it can. `pdf_print` runs the fit once the print fonts are in, then bakes the fade
into the photo at its final width. Without the script the photo is 54%. The flag stands on its own line above the word, larger than on a portrait
card. One per page: 111 × 80 mm with the same 3 mm bleed. On A4 they stand
2 across, 4 down on an upright sheet; the backs sheet swaps the two columns, which a
long-edge flip of an upright sheet undoes, so no card prints upside down. The title
card puts its mosaic on the left two thirds; the guide card has its header across the
top; its front has the boxes left and the steps right.

## The glow behind the text

As on the app card (`CardPhotoGlow`), the text does not sit on white but on a soft
field made of the card's own photo (`_card_field.html`): the photo mirrored into the
text area, shrunk to a few pixels so only its colours are left, grown back smooth,
saturated a little, then washed four fifths of the way to white and lighter still behind the words.
The photo fades into it instead of into white, so each card glows in its own colours.
`pdf_print` paints the fields after the landscape fit, then bakes each photo's fade
onto its field (both flat JPEGs, the same in every PDF viewer). A card without a photo
stays white.

## Type and titles

On word cards the word is EB Garamond and the IPA Charis SIL, as in the app; the topic
line, description and example are Inter (`fonts.py`), a plain sans close to the phone's
own font. The topic line names only the topic the export was made from (a card outside
it keeps its own topics), then the photo's credit or date. On landscape cards the word, its IPA and its description each have room of their
own. The title card's topic never breaks inside a word: `_title_fit.html` steps its font
down until every word fits the panel ("Saturday" on a landscape card), and `pdf_print`
runs it again before printing.

Chromium prints unhinted (`--font-render-hinting=none`, `pdf_print.CHROMIUM_ARGS`). Hinted,
Linux's default, every letter's width is rounded to a whole pixel, which shows as uneven
gaps between the letters of small text (description, example, IPA). The example is a step
lighter than the description.

## Words start with a capital

As in the app (`ensureDescriptionCapitalized`), a card's word and its description start
with a capital letter, whatever case the lemma is stored in ("kat" prints as "Kat"); the
rest keeps its case.

## A4 sheets: room to cut

A4 sheets (both orientations) leave white between and around the cards so they can
be cut with a margin of error: 4 mm gaps, at least 5 mm to the paper edge, the grid
centred so a duplex back still lands on its front. To fit, each card is drawn at
92.9% of A7 (`--card-scale` in `card_a4_sheet.html`: the card is laid out at full
A7 size inside `.card-fit` and scaled down, so text wraps the same as on an A7
card). A4 sheets have no bleed; the single-card A7 PDFs are unchanged.

## Code

- API: `app/api/v1/endpoints/flashcard_exports.py`,
  `app/services/flashcard_export_service/` (`exports.py` rows and limits,
  `worker.py` job and sweep, `files.py` storage), `app/models/flashcard_export.py`
- Rendering: `app/services/flashcard_service/html_export.py`
  (`render_pdf_in_parts`), `pdf_print.py` (`fit_and_merge_pdfs`),
  `card_images.py` (photos from the bucket, downscaled for print)
- App: `features/dictionary/data/flashcard_export_service.dart`,
  `presentation/controllers/flashcard_exports_controller.dart`,
  `presentation/widgets/drawers/flashcard_exports_sheet.dart`,
  `export_flashcards_drawer.dart`
- The old synchronous `POST /flashcard-export/pdf` stays for app builds from
  before this change. It queues the same job, waits for the worker (up to 5
  minutes, then 504; the export still finishes in the history) and answers
  with the PDF: the API never prints.
