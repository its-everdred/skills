# Prompt for a peer agent (send this first, before gathering)

Fill the brackets; the user pastes it into the peer's session.

```
You are <peer name> (<machine/repo it owns>). <Your name> merges both halves into one standup brief for a voice model
that will interview <user>. Writing only: do not resume work or spend provider budget.

Write your half covering everything since <anchor: last brief / decision X, date>:
1. What shipped (merged AND live), what didn't, what's in flight or paused: plain words, IDs in parentheses.
2. Problems: symptom, root cause, fix and owner; what burned tokens or thrashed.
3. <Initiatives the user named>: state, comparison, what is and isn't used, strengths, issues, next.
4. Your order of work (build queue) and whether the stored queue matches it.
5. Budgets you can read, with reset times.
6. Your most valuable questions for the user (at most 8), each with a recommendation and what it unblocks.
7. What you'll do after the review.
8. Visuals for the board (references/board.md): screenshots of what shipped or broke, and numbers to draw as bars or
   flows, saved as `board-<peer>.json` cards plus a `media/` folder (JPEG, ≤720 px wide) next to your half.

Start from your previous report <path> and update it. Save to <path>, then post one line on <channel>:
"<Your name>: standup half ready at <path>".
```
