# Playful theory questions — design

Date: 2026-12-20. Size: small change.

## Intent

Theory (grammar) questions in lessons look flat: grey tiles, green/red fill, a sound, then the
card flips to its rule. Nothing moves, nothing vibrates, nothing builds across the lesson. Make
answering feel rewarding so a 10-question review lesson is fun to finish.

## Goals

- A kind label above the question (icon + "Pick one" / "Fill the gap" / "Match the pairs" /
  "Put in order") in Talivo gold.
- Raised, pressable tiles (bottom edge that sinks on press) with a light tap haptic; MCQ tiles
  get A/B/C/D letter badges.
- Right answer: tile pops (scale bounce) green with a ✓, a firmer haptic and a small gold burst.
- Wrong answer: tile shakes, red with ✕, error haptic, then may be tried again.
- Shake/pop also on fill the gap, match and order.
- A "🔥 N in a row" streak in the question card for first-try rights in the lesson; a miss resets it.
- The explanation after answering sits in its own card with a 💡.
- Reduced motion (MediaQuery.disableAnimations) turns off pop, shake and burst.

## Non-goals

- Vocabulary exercises do not change.
- The flip to the rule, scoring, the outcome reported to the lesson, and sounds stay as they are.
- No new packages (burst and shake are hand-drawn with Flutter animation).

## Approaches

1. Reusable motion widgets (`QuestionPop`, `QuestionShake`, `QuestionBurst`) wrapped around the
   existing bodies, keyed on a tick that the question view bumps on each right/wrong try. —
   **Picked**: keeps the bodies' logic intact, works for all four kinds, easy to test.
2. Turn every body into a StatefulWidget with its own controllers. Rejected: duplicated animation
   code in four places.
3. Add a package (confetti / lottie). Rejected: a new dependency for a ~60-line burst.

## Decided

- Streak lives in the lesson (`ExerciseCarouselWidget` keeps the count across theory questions);
  shown inside the question view.
- Haptics: `HapticFeedback.selectionClick` on tap, `mediumImpact` right, `heavyImpact` wrong.

## Left to the builder

Exact durations, colours within the existing question palette, and the label copy in the other
locales.
