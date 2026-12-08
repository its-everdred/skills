# Brief template

Sections in this order. Leave out a section that has no news.

```
# <Project> standup, <date>

How to use this (for the voice model): see "Guide for the voice model" below. Interview the user with the
questions, one at a time, most important first.

## The one-minute version
- What changed since the last brief (in terms of what a player, creator or user can now do).
- What works or is underway; what comes next.
- The biggest problem, its effect, the proposed fix and its owner.
- Missed promises from the last brief, named.
- Budgets in one line each: used %, reset, fallback order.
- Decisions today (topic names only): 1 …, 2 …, 3 …

## Questions to talk through (5–7, most valuable first)
<one block per question, format below>

## For later (answer by text)
<the rest, same format, shorter>

## Already decided (don't ask again)
<one line each: decision, date>

## Part one: <owner A> (<what they own>), as of <time>
1. Short version
2. What shipped / what's live / what isn't (verifiable status)
3. Problems: symptom, impact, cause, fix, owner, next evidence
4. <Initiative updates the user asked about>
5. Order of work (queues), and whether the stored queue matches reality
6. Review items waiting on the user (what, how many, where)
7. What I'll do after the call

## Part two: <owner B> …   (kept in its own words and order)

## Guide for the voice model
<from voice-agent.md, trimmed>
```

## Question format

```
N. **<Plain-words title as a question?>** <What it is, what happened, why it matters now: 2–3 sentences.>
   *Recommended: <choice>, because <reason>.* <The real alternative and its consequence.>
   *Unblocks:* <what>. *Without an answer:* <what proceeds / what waits>. *Owner:* <who acts on it>.
```

- One decision per question. Split parts that could get different answers (run a trial / switch systems / fund the
  integration).
- When two owners agree on a recommendation, say so; when they differ, give both.
- A small-items question at the end may bundle trivial yes/no asks (a login to run, a deploy to approve), each with
  the exact command or link.

## The one-minute opening, worked example (shape only)

> Since the last update, the new character picker went live, and the orchestrator stopped sending healthy workers
> back through the queue. Both machines are paused. The next game change is the versus board; it has taken eight
> attempts because the design check still flags faces you asked to keep, so the proposal is to make that check
> advisory until it learns your exception. The first decisions are when and on what budget to restart, whether the
> design check should block meanwhile, and what a fair second trial of the alternative dispatcher should prove.
