---
name: meta-improve
description: Use for '/meta-improve', 'meta pass', 'hourly retro', 'what did we learn', or when the hourly listener this skill starts wakes the agent. Reviews the last hour of work in any repo or process for patterns (what the user pushed back on, iterated on or emphasised; hiccups; manual steps), writes an hourly log for the record, and persists each lesson where future agents will actually act on it (the skill, tool, memory or project rule that governs that step) without letting those files balloon.
---

# Meta-improve

An hourly look back that makes the next hour better. Two outputs, kept apart on purpose:

- **The log** is history: what happened, the patterns, the reasoning. Detailed is fine; nobody acts on it.
- **The persistence** is behaviour: small edits to the skills, tools, memory and project rules that future agents load.
  If a lesson lives only in the log, it is lost. The log never substitutes for an edit.

## 0. Keep the listener running

The listener must never wake the agent in an hour the user said nothing. So no `CronCreate` timer (it fires a turn
every hour); instead, on first use in a session, start `~/.claude/skills/meta-improve/scripts/listen.sh <repo dir>`
with Bash `run_in_background`. It checks hourly in silence and exits only when the user has written since the last
pass; its exit is the wake-up. Run the pass, then start it again. It dies with the session; say once that it is
running. Delete any leftover meta-improve cron job (`CronList`).
A project whose owner wants a pass every hour regardless (its CLAUDE.md says so) runs the listener with `MI_ALWAYS=1`:
it then wakes every interval, and the pass runs on the fleet's own signals (logs, metrics) when the user was quiet.

**Catch up when the listener died.** A context compaction or a resume kills the background shell without a wake-up.
On first use in a session, and whenever a pass starts, look at the newest log under `docs/meta/` (or the fallback
dir): if it is older than ~70 minutes and the user wrote in the gap (`signals.py --since <minutes since that log>`),
the hours since it were owed. Run one pass per owed hour, in order, each from that hour's signals only, and write its
log at the hour it covers. Never reach back before the last log or before the session started: history outside the
window the listener should have been running is not owed, and a huge catch-up is itself a smell to log once.

## 1. Gather the hour

```bash
python3 -I ~/.claude/skills/meta-improve/scripts/signals.py --since 60
```
(`--transcript PATH` for another session; set `CLAUDE_CONFIG_DIR` for a second login.) It lists every user message,
interruptions, tool errors, files edited 3+ times and repeated commands. Read it, then skim the transcript where a
signal needs context. Also read the previous log's "to watch" list.

**When this session runs agents** (an aiur Executor, background workers): also read what the agents did this hour:
their logs, workpads, PR bodies and outputs (screenshots, clips). Look for silent degradation: stand-ins or
placeholders shipped as real work, "could not reach / dangling / refused / skipped", workarounds recorded as
shortcuts, Commands that failed to post, and any expectation mismatch (an agent assumed a file, index, command or
result that wasn't there, or got an answer it didn't question). Read the logs with judgment; a pattern-grep only says
where to look. Each one is a defect: find the root cause (sandbox, skill, prompt, tool),
file a ticket with that research and a priority, and fix it now when it is small. Treat it like user pushback.

**Fix the cause, not the instance.** Every recovery you or an agent did this hour (a relabel, a restart, a requeue, a
hand-copied file) is a defect report, not a fix. In this same pass, for each one: find the root cause, then either fix it
or hand it to whoever owns that code (file the ticket in their tracker, message their agent or session with the evidence
and the fix you want, ask for a sha or PR), and record the owner and ticket in the log. A workaround written into a
project rule without an owner ticket is incomplete. A workaround applied twice means last pass missed this step, so say
so in the log.

**Account for every open ticket, not only alerts.** When the session runs a fleet, run the project's ticket ledger (a script that prints one STUCK line per open ticket idle past its state's limit; OGM: `scripts/meta/ticket-ledger.py`, also inside its health audit). Every STUCK line gets an action this pass: resume, rework with a reason, merge, a blocker named, or an explicit hold. The pass is not done while any STUCK line is unexplained. A project without a ledger gets one this pass. Alerts only show what broke loudly; a ticket that silently stopped moving shows up only here (OGM 2026-12-01: 31 idle tickets, some for days, under hourly passes that read alerts only).

**Nothing carries over silently.** Read the project's own audit output in full: never filter it with grep -v, and never reduce it to a count. A finding still present from the previous pass escalates to the top. Fix it in this pass and tell the user, because a problem that survives an hour was missed, not deferred. Waiting asks, hung jobs, and one symptom across many tickets (that's your tooling, not the workers) are the usual ones.

## 2. Find the patterns

Look for these, in this order. Each one is a candidate lesson.

1. **Pushback and corrections.** The user said no, "I don't like", "instead", "again", undid a choice, or repeated an
   ask. What rule would have produced the right thing the first time?
2. **Iteration loops.** The same thing reworked 3+ times (files edited 3+ times, renders redone). What missing step
   (a lineup, options first, a check) would have shortened it?
3. **Emphasis and taste.** What the user stressed, praised or kept choosing: visual taste, process preferences, tone.
4. **Hiccups.** Tool errors, wrong assumptions, a wrong path taken, time lost waiting, a check done wrong (for
   example a montage sorted out of order). What one change prevents the repeat?
5. **Manual steps.** Anything done by hand twice that a script or tool could do. Automate it or note the script.
   **Waits come first:** list every stretch this hour where an agent or the user sat idle on someone else (a worker
   waiting for a host step, a review, a merge; a verdict nobody relayed; a fleet idle while work was queued), with how
   long. Remove the biggest one this pass: a loop or hook that does the step without a person, or a tool that lets the
   waiting agent do it itself. A person in the loop only for judgment, never for routing or running a command.
6. **Carried claims.** Re-verify anything you are about to repeat from an earlier log; mark it "unverified since"
   if you can't.
7. **Capability gaps.** When the user judged output poor ("looks added", "doesn't match"), list every skill that covers
   that kind of work: project skills, vendored and plugin skills, and generators. Check which ones the work actually
   loaded (the project's skill-usage scan, if it has one). If none was loaded, fix the routing. If two or more could do
   it and nobody has compared them, queue a bake-off: the same small sample through each approach, judged by a scripted
   check plus a side-by-side look. Record the winner per kind of work in the project's capability matrix, so the next
   agent knows which skill to load.

Drop anything that only mattered once. A lesson needs a reason it will recur.

## 3. Persist each lesson where it will be acted on

Pick the narrowest home that the next agent doing that step will load:

| The lesson is about | Put it in |
|---|---|
| how a recurring task is done | the skill for that task (edit in place) |
| a repeated manual step | a script or tool, and one line in the skill that points to it |
| this user's taste or process preferences | memory (feedback type, with why and how to apply) |
| a fact about this repo or project | memory (project type) or the repo's CLAUDE.md / AGENTS.md if every agent needs it |
| a missing skill the work keeps needing | a new, small skill (only when no existing skill fits) |

**Anti-bloat rules (hard):**
- Edit before adding. Rewrite the sentence that was wrong instead of appending a correction.
- One rule, one place. Link to it elsewhere; never copy it.
- Net growth per pass: at most ~15 lines across all skills. If a lesson needs more, it belongs in a script or a
  `references/` file the skill links to.
- A SKILL.md over ~250 lines gets tightened in the same pass: merge, cut obsolete rules, move detail out.
- Delete rules the user has since reversed. Stale rules are worse than none.
- Check before writing: grep the skills and memory for the idea; update the existing line if it is there.

Commit edits to repos you own (project skills with the project; this skills repo on a branch with one rolling PR,
`meta-improve/updates`, unless its README says otherwise). Never edit the user's product code from this skill.

## 4. Write the log

`<repo>/docs/meta/<YYYY-MM-DD>/<HHMM>.md` when the repo has `docs/`, else `~/.meta-improve/<repo>/<YYYY-MM-DD>/<HHMM>.md`:

- **Hour in brief:** what was worked on, in a few lines.
- **Patterns:** each with its evidence (quote the user, name the file or command).
- **Changes made:** each persisted edit, with its file, so the record shows where the lesson lives now.
- **Considered and dropped:** with why (one-offs, already covered).
- **To watch:** patterns seen once that may recur; the next pass checks them.

## 5. Report

- **Attended** (a user message opened the turn): a short summary of the changes made.
- **Unattended** (the listener woke you): one line per persisted change and per root cause handed to an owner; **nothing** if there were none. The log is written
  whenever a pass runs (the listener never wakes you for an hour without user messages). Never interrupt in-progress work beyond the pass itself: do it, then resume what you were doing.
