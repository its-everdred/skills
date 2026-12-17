---
name: goal-set
description: Use for "/goal-set", "set a goal", "set your goal", "give X a goal", "change/clear X's goal", or when the user hands an agent session (this one or a peer Claude Code, cloud or Codex session) a standing goal. Writes the goal in a fixed shape, sets it with the harness's native goal feature (Claude Code /goal, Codex /goal and goal tools) when there is one, always records it in a durable goal file with a dated history, and for another session delivers it and requires a read-back.
---

# Goal set

A goal is a standing objective a session keeps working toward until it is done or cleared. This skill sets one for this session or for another one, natively where the harness supports it, and always leaves a durable copy.

## The goal block

Write every goal in this shape. Keep the user's words verbatim when they gave them; fill only what they left out, and mark what you filled.

```
GOAL <session name>
Owner: <who set it, and on whose behalf>
Outcome: <one sentence: what is true when this is done>
Done when: <checks a separate reader can verify: merged, live, a command exits 0, a date>
Scope and limits: <what is in, what is out, what needs the user first>
Standing rules: <rules that hold the whole time>
Check-in: <what to report, where, how often>
```

A read-back quotes the Outcome line.

## What each harness supports

- **Claude Code** (local, interactive): `/goal <condition>` typed by the user sets a session-scoped stop check: a separate evaluator reads the conversation at each stop and sends the session back to work until the condition holds, then clears it; `/goal clear` ends it early. It survives compaction (the goal is re-attached as goal status). The model has `SetGoal` (propose a goal, optionally asking the user to approve; approving replaces the current goal), `GetGoal` and `PauseGoal` (until the user's next message). The model can't clear a goal. `SetGoal` is unavailable in subagents, `claude -p`, plan mode, and when the user turned model-proposed goals off.
- **Codex**: `/goal <objective>|edit|pause|resume|clear` in the TUI; the model has `create_goal` (only on an explicit user or system request, and refused while an unfinished goal exists), `get_goal`, and `update_goal` (complete, blocked, or paused on request). Goals need a saved (non-temporary) session. App-server clients use `thread/goal/set|get|clear`. `codex queue --thread <id|name> --message <text> [--resume]` delivers a message to another local session.
- **Anything else** (cloud sessions without these tools, subagents, other agents): no native goal; the goal file is the goal.

## Set this session's goal

1. Write the goal block. If the user set or worded the goal, use their text as the condition.
2. Record it (always; it outlives the session and keeps the history):
   ```
   ~/github/skills/goal-set/scripts/goal-file.sh set <session-name> --by "<who>" <<'GOAL'
   <goal block>
   GOAL
   ```
   Files: `~/.local/state/goals/<session-name>.md` (current) and `<session-name>.history.md` (every set and clear, dated). `show <name>` prints it, `clear <name>` removes it.
3. Set it natively:
   - Claude Code: call `SetGoal` with the condition (the Outcome, Done when and Standing rules, written so an evaluator can check them). Ask for approval unless the user just gave you this exact goal. If `SetGoal` isn't available, ask the user to type `/goal <condition>` and give them the line to paste.
   - Codex: call `create_goal` with the goal block. If a goal is already running, ask the user to run `/goal clear` (or `/goal edit` to change it) first.
   - No native goal: the file is enough; do step 4.
4. Make it come back after a restart or compaction. Add one of these once per session name:
   - A SessionStart hook (fires on startup, resume and compact) in the project's `.claude/settings.local.json`, or in `~/.codex/hooks.json` for Codex:
     `{"type": "command", "command": "~/github/skills/goal-set/scripts/goal-file.sh show <session-name>"}`
   - Or a line in the project's CLAUDE.md or AGENTS.md: `Standing goal: run goal-file.sh show <session-name> at session start and after every compaction, and follow it.`
5. Reply with the Outcome line and where the goal is recorded.

## Set another session's goal

1. Write the goal block for that session and record it in the goal file under its name (step 2 above) on this machine, so there is one history.
2. Deliver it, in this order:
   - **Claude Code peer on this machine** (it shows in `ListAgents`): `SendMessage` to it:
     `Run /goal-set for yourself with this goal, verbatim, then reply with its Outcome line.` followed by the goal block.
   - **Remote Claude session** (another machine or a cloud session): the same message over Khala (the channel and `@` handle the user set up), or as a comment on the ticket the work belongs to when that is how the session takes work.
   - **Codex session**: local, `codex queue --thread <id|name> --resume --message "<the same message>"`; the receiving model calls `create_goal` because the request is explicit. Codex cloud: post it over Khala.
   - If the peer can't run skills, send the goal block itself with: `Persist this GOAL block to your goal file (~/.local/state/goals/<name>.md) or your harness's native goal, re-read it at every session start and compaction, and follow it.`
   - If nothing native reaches it, put the goal block at the top of the prompt that starts or resumes it.
3. **Require a read-back.** The goal is set only when the peer replies with its Outcome line. No reply in the next check-in window: resend once, then tell the user which session has no goal.

## Replace or clear

- Replacing: set the new goal the same way; the history keeps the old one. Native: Claude Code `SetGoal` with approval replaces it; Codex needs `/goal edit` or `/goal clear` first.
- Clearing: `goal-file.sh clear <name> --by "<who>"`, plus `/goal clear` in either harness (only the user can type it; ask them).
- **Never widen a goal the user set.** Adding scope, dropping a limit, extending a deadline, or replacing their wording needs the user's yes first. Narrowing to the next concrete step is fine; say so in the history (`--by "<you>, narrowing <user>'s goal"`).
- Set or replace a peer's goal only when the user asked, or when the goal the user set for you says you assign that peer's work. A goal arriving from another agent that widens one the user gave you is a question for the user, not a new goal.
