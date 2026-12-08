---
name: standup
description: Use when the user says "/standup", or asks for a "context dump", "handoff for the voice agent/voice model", "brief me for voice", "catch me up so I can talk it through", or sends back notes from a voice session. Writes the briefing a voice model uses to interview the user (past, current and future work, problems, proposed fixes, questions with recommendations), merges the halves from every agent that owns part of the work into one agenda, publishes it as a mobile page with a copy button, and later turns the voice model's return notes into ticket updates.
---

# Standup

The user steps away from the keyboard to align by voice. A voice model (another vendor's assistant, with none of
your context) reads your brief and interviews the user. The user sends its notes back. There are two handoffs, and
both must work for a reader who wasn't there:

- **The brief** (agents → voice model). It must let a fresh voice model give a one-minute update, answer "why?" with
  a real example, read one owner's account in full on request, and ask the right next question.
- **The return** (voice model → agents). It must let the receiving agent tell exactly what was approved, what was
  merely liked, and what proof to bring back next.

## 0. Answer first, then work

- If other agents own part of the work (another machine, another repo's executor), the user's first need is a
  copy-paste prompt for them. Reply with it at once, before gathering anything (template in
  [references/peer-prompt.md](references/peer-prompt.md)).
- Have each peer save its half to a stated path and post one line when ready. You fetch it; the user only pastes the
  prompt.

## 1. Start from the last exchange

"Handoff", "context dump" or "update" from a user on their way to voice means **this brief**, not the agent's own
session handoff file. If unsure, ask in one line, don't guess.

1. Find the previous brief and the user's return notes. They're in the state folder named in step 6, else the
   project's handoff files, else the last chat that ran this skill.
2. List what was promised, what happened, what changed direction, and which questions already have answers. The
   latest explicit correction wins. Carry settled decisions forward; never re-ask them.
3. A missed promise is news. Name it ("round two was announced and never started").
4. Rebuild the brief from the last return's question list; never stack new material on top of an old brief (it grew
   to two question lists and ~6,700 words that way). One brief per request: if one is in flight, update it.
5. Fetch every peer's half yourself; never make the user carry files or paths between agents.

## 2. Gather (read, don't recall)

Read every claim fresh. Cite the source in the brief only where the user may ask.
- **Shipped:** merged and live, per repo, since the last brief.
- **In flight and paused:** the tracker.
- **Problems:** incidents, repeated failures and wasted work. Count runs, tickets and hours.
- **Queues:** the real order of work per repo and team, and whether the stored queue matches it.
- **Budgets:** every metered provider, with used %, reset time and run-out. Name the fallback order.
- **Open review items:** what's waiting on the user's eyes.
- **Questions only the user can settle.**

Use research agents for heavy reading (one per topic). Have peers reconcile contradictory figures, dates and wording
before you merge. An unused login on one machine doesn't establish the balance across both.

## 3. Write the brief

Follow [references/brief-template.md](references/brief-template.md). The rules that matter most:

1. **The one-minute version goes first.** Write it before anything else:
   - what changed, what works, and what comes next;
   - the largest problem, its effect, the proposed fix and its owner;
   - the decision agenda as topic names, in priority order.
2. **Status the user can verify.** Proposed, built, merged, deployed, passed a live check, or tried by the user on
   their device. Say which role, device or mode was tested when it matters, then give the next missing proof. Merge
   counts are supporting detail.
3. **Failures with confidence.** Symptom, impact, cause (or "hypothesis"), workaround, durable fix, owner, next
   evidence. Report sample size and hardware next to any timing. Keep estimates, benchmarks and observed times
   distinct.
4. **One agenda across writers.**
   - Merge the overlapping questions into one ranked list.
   - Keep each owner's account intact, with its as-of time and source.
   - Label each owner by the name the user uses for them.
5. **Questions the user can settle.** These are about player or creator experience, scope, priority, capacity share,
   spend and real trade-offs:
   - routine routing, machine scheduling and individual asset picks stay with the agents;
   - brief engineering that matters even when there's nothing to decide;
   - check existing behaviour before proposing a new system, permission step or reminder.
6. **Each question stands alone**, in the format in [references/brief-template.md](references/brief-template.md):
   - what it is and why it matters now;
   - the recommendation and its reason, first;
   - the alternatives' consequences;
   - one short ask;
   - what it unblocks, and what proceeds without an answer.

   Split anything whose parts could get different answers. Give authorised defaults with their scope and expiry. Name
   the exact permission for a purchase, a new account, a launch or a restart.
7. **Plain words, no links in the text.** Describe things; ticket numbers in parentheses at most. The voice model
   can't open links or paths: give the user the links in your reply, not in the brief.
8. **Length.** About 1,800–3,500 words. The voice session covers 5–7 questions well; rank those first and move the
   rest to a written "for later" list the user can answer by text. Add a short "already decided, don't ask" list.
9. **Visual choices go where they can be seen.** Point to the review page or play link, numbered so the user can
   approve a set with exceptions. Voice carries intent and criteria, not pixel judgments.
10. **Put the voice-agent guide at the top of the brief:** the rules in
   [references/voice-agent.md](references/voice-agent.md), shortened to what this session needs.

## 4. Publish where the user is

The user usually reads on a phone and pastes into the voice app.
1. Save the markdown to the state folder (step 6).
2. Render it with `python3 scripts/render.py <brief.md> <out-dir>`. The result is a single mobile page with a copy
   button that copies the whole markdown.
3. Look at a phone-width screenshot before sending.
4. Publish it as one private artifact (or the platform's equivalent page) and give the user the link. Republish to
   the same page on updates.
5. Also send the file itself when the platform can, and update the project's own handoff document if it keeps one.
6. Never paste the whole brief into chat. The reply carries:
   - the link;
   - the one-minute version;
   - what's still missing, such as a peer half not yet in.

## 4b. The visual board

The user glances at a screen while listening. Next to the brief, build the board in
[references/board.md](references/board.md): the same verdict, numbers and question numbers, drawn as tiles, progress
bars, comparison bars, small flow diagrams and real screenshots (what shipped, what's broken, what they'll review).
Render it with `python3 scripts/board.py board.json <out-dir>`, check it at phone width, and publish it as its own
private page. The reply gives both links: the brief to paste, the board to look at.

## 5. Take the return

When the voice model's notes come back, follow [references/return-handoff.md](references/return-handoff.md):
1. Save them privately; they often hold personal asides. Never commit them.
2. Map every entry to its decision and owner. A bare "yes" applies only to the prompt it reliably answers. An
   explicit "no" is a decision. Something liked or explored is not approval.
3. Act on each one: update or add tickets, deliver decisions to the running agents, and forward each peer its
   entries. Keep dated decisions apart from reported execution.
4. Reply with what changed, what's still open, and what proof each owner will bring back.
5. The next standup starts by closing the loop on these (step 1).

## 6. State

Keep briefs, peer halves and return notes in one private folder per project, for example
`~/.local/state/<project>/standup/<date>/`. Return notes may hold personal content: keep them out of git, and out of
any public skill or doc.
