# Offer a new course generation to learners

Approved 2026-12-23.

**Why:** a new generation of a pair's course (new model or prompt) does not move its learners, and nothing
tells them it exists. The course should be able to improve without taking progress away unasked.

**What**
- `GET /course/status` also says whether a newer generation is ready for the learner (`new_generation`).
- Ready: newer than theirs, at least `MIN_CARDS_FOR_COURSE` written cards, and every card written of A1
  and of each level the learner has cards in.
- Theory tab: a sheet, once per generation: start it (resets Theory progress; vocabulary stays) or Later.
- Settings: the "Reset course" row becomes "New course available" with Start and the same warning.
- Starting, or a reset, pins the newest ready generation; none ready: the learner's own one again.
- No progress on the old one: they move by themselves, without the sheet.
- Making a generation never deletes one that learners are on. Generations nobody is on are deleted
  when a new one is stored, by the rule of today (same text model).

**Not:** carrying progress over; telling learners about models or prompts.

**Approaches:** offer it and let the learner choose (picked); move everyone (progress lost unasked); map old
progress to the new cards (names and order differ between generations, so unreliable).

**Builder's calls:** "seen" is kept on the device, like the finished-pack message.
