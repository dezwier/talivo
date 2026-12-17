# Shared learn hub: Learn (vocab) and Course (theory) look alike

## Why

The Learn tab (word cards) and the Course tab (theory cards) both teach cards with Leitner bins,
but their hubs look different. Learn shows today's lessons and the bins, on one screen. Course
shows today's lessons and then the whole goose board of a CEFR level, which is a lot of scrolling
once the learner is further along. The two tabs should feel like the same app: the same hub
shape, with each showing its own cards.

## What the learner sees

Both tabs, top to bottom, on one screen (the bins fill the height that is left, as on Learn now):

```
  Greeting                                  (as now)
  Today: Review / New / Practice cards      (LearnHubSessionCards, as now)
  [Course only] Path strip                  "A1 · stop 7 of 15  ›"  ●──●──◉──○──○
  Learning bins title + bins chart          (LeitnerDistributionCard)
```

- **Learn (vocab)** looks as it does today. No path: new words stay free choice through the
  filters, and the filter button stays in the corner of the bins card.
- **Course (theory)** gets:
  - **The path strip**: one row showing the current stop and up to two stops on each side (done
    stops filled, the current one highlighted, later ones locked, as on the board), with the
    current stop's level and "stop N of M". It always shows the current stop's level, whatever
    level was last looked at on the board page. When the whole course is done, it shows the last
    stops of the last level, all done. Tapping the strip opens the full board.
  - **The bins chart** of the pair's theory cards, the same chart as Learn. Tapping a bin lists
    its cards in a sheet; tapping a card opens it as now (`showTheoryCardPreview`). Cards in
    stops the path still keeps locked are listed but shown locked and do not open, so the bins
    never go around the path's order.
- **The full board** becomes its own full-screen page: the CEFR tabs and goose board as they are
  now, opened on the current stop's level and scrolled to that stop. The level picked on the
  page belongs to the page; closing it forgets it. Stops open as now. Anything there that starts a
  lesson (Learn in a stop's sheet, a practice stop, Continue) closes the page and starts the
  lesson on the Course tab, where lessons run now.

## Goals

- One hub layout that both tabs use, so later changes land on both.
- The Course hub fits one screen, like Learn.
- Theory progress is visible as Leitner bins.

## Non-goals

- No path for vocab, and no change to how New picks words.
- No merging of the two tabs.
- No new endpoint: the board already sends each card's `leitner_bin`, `in_deck` and `due`. The
  one API change is three fields added to the board response (below).
- No change to the lesson cards (`LearnHubSessionCards`) or to lessons themselves.

## Anti-goals (failure even if it works)

- The Learn hub changes for the learner: its fit-one-screen behaviour, tutorial keys (tour),
  filter chip, bin drawer, refresh and loading must stay as they are.
- The Course hub scrolls through a long board again.
- Two copies of the hub layout that drift apart.

## Approaches

1. **One shared layout (picked).** Extract the Learn hub's one-screen arrangement into one layout
   widget with slots: header, session cards, an optional middle strip, the bins card (title,
   chart, optional corner action). Learn fills it without the strip; Course fills all slots, and
   its board moves to its own page. Costs careful work on the Learn hub; keeps the tabs matched.
2. **Rebuild only the Course tab to look like Learn.** Faster and leaves Learn untouched, but two
   layouts that drift. Rejected for that reason.
3. **Fold the board on the Course tab** (stops around the current one, "Show all" unfolds).
   Smallest change, but unfolded the hub no longer fits one screen and never matches Learn.
   Rejected.

## How (decided)

- The layout lives in `features/learn/presentation/widgets/` beside `LearnHubFillColumn` and
  `LearnHubSessionCards`, which Course already imports. It is built from what
  `lesson_start_widget_actions.dart` does today (`LearnHubFillColumn`, the bins card's
  backdrop and border, the bins title, banners), so the Learn hub renders the same.
- Theory bins are counted on the phone from the board's steps (made cards only), into a
  `LeitnerDistribution`, so `LeitnerDistributionCard` draws them unchanged. Theory cards follow
  the same Leitner rule as word cards (`update_srs_for_theory_card` → `apply_leitner`), whose
  graduation bin and review intervals are platform settings on the server
  (`get_leitner_graduation_bin`, `get_leitner_review_intervals_hours`). `GET /course` adds
  `graduation_bin`, `review_intervals_hours` and `review_interval_bin_8_plus_hours` from those settings, so the theory chart uses the
  same values as the word chart. An app without them falls back to the defaults
  `LeitnerDistribution` already has.
- The chart colours cards by bin, as on Learn. The lesson card's "mastered" share keeps using
  the card's graduated flag; the two can differ for a card that graduated and was later failed
  below the graduation bin. That is left as it is.
- `selectedCefr` stays in `CourseController` for the board page only: opening the page sets it
  to the current stop's level, and the strip reads `CoursePath.current`, never `selectedCefr`.
- The bins move after a Course lesson when the board reloads (`_refreshBoardAfter`), and pulse
  meanwhile, as the lesson cards' counts do.
- While the board loads, the Course hub shows a pulsing placeholder the size of the finished hub
  (as `LearnHubLoadingPlaceholder`), not the board's placeholder. The notes (no language pair,
  failed, being prepared) stay as they are.
- Files stay under ~800 lines (AGENTS.md); new widgets in `course/presentation/widgets/board/`
  (strip, bin sheet) and `course/presentation/screens/` (board page).

## Left to the builder

- The strip's exact look, as long as it reads as a piece of the goose board.
- What bin 0 / "new" shows for theory: match what it means on Learn (cards not learned yet).
- The bin sheet's look, reusing the Learn bin drawer's pieces where they fit.
- Widget tests: the Learn hub unchanged (fills one screen, filter chip, bin tap), the Course hub
  (strip opens the board page, a stop's Learn on that page starts the lesson on the tab, a bin
  tap lists its cards).
