# Trophy art

`python3 tool/trophies/generate.py` (from `app/`) draws the trophies in `assets/images/trophies/`.
It needs Node with Playwright and its Chromium (the SVGs are rendered to PNG by `render.js`) and
the IPAGothic font for the kana of the Symbols emblem.

A trophy is three layers, stacked by `TrophyArt`
(`lib/src/features/profile/presentation/widgets/trophy_art.dart`):

- the cup: `{learn,graduate}_{week,month,year}.png`. Blue with a seedling for learning, gold with
  a mortarboard for graduating; a longer period has a larger and richer cup (a week's is small and
  plain, a month's has a lid, a year's stands in rays and laurels with a crown, a wreath and gems);
- the subject's emblem on the cup's medallion: `emblem_{symbols,words,phrases,rules}_{learn,graduate}.png`;
- the language's flag (`assets/languages/`) in the window of the plinth.

So a new subject is one more emblem, and a new language needs nothing here. The script prints
where the medallion and the window are, per period, as parts of the image's width and height:
after changing a cup's measures, copy that into `TrophyArt._layouts`.

`write_*.png` are the cups of the old Write trophies, which are no longer awarded or shown.
`build/` holds the SVGs of the last run and is not committed.
