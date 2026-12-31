---
name: switch-login
description: Move Claude Code chats to the other Claude login on this machine: this one, several by name, or all. The new chat continues the newest conversation with the same goal, listeners and name; the old one stays open, paused and marked with a stop sign. Use for /switch-login, "switch logins", "move this chat (or these chats, all chats) to my other account", "which chats run on which login", or a condition the user set earlier ("at 96 % usage"). You can run it yourself; the user need not type the command. Cloud chats move with a handoff instead (see below).
---

# Switch login

`scripts/convos.py` does the work. You read its overview, decide, handle what it refuses, and check the result.

```bash
S=~/.claude/skills/switch-login/scripts/convos.py
$S status                              # every running chat on both logins
$S plan   NAME... | --all | --self     # what would happen; changes nothing; exit 1 if something stops it
$S switch NAME... | --all | --self     # do it
```

`--all` moves the chats named under `"pinned"` in the settings (without that list: every named chat). It never touches cloud chats or
background agents. If one of them has a STOP line, `--all` moves none.

`--to default|second` picks the login (without it: the one this chat isn't on). `--no-rc`, `--no-artifacts`. `--force` goes
past a STOP line: only after you looked at that chat yourself.

## Steps

1. **`status`, then `plan`** for what the user named. Tell them in one line per chat what moves. If they already said to
   switch, don't ask again.
2. **Solve every STOP line** (table below). Never use `--force` to get rid of a line you don't understand.
3. **Before moving your own chat** (`--self`, or `--all`, which moves it last): push or commit what is unfinished, end or
   hand over your background agents (they end with you; the copy only knows what is written down), write open work
   where the copy finds it (`/handoff` for a long job), then run `switch` and **end your turn at once**. The rest
   runs by itself when your turn is over: this chat is paused and the new one gets its first message.
   `switch` first asks every other chat, all at once, to finish its task, write a `/handoff` and stop, and waits up to 45 minutes for
   that. Only then does it copy. A chat without a handoff in time isn't moved. Run it in the background and read its output.
4. **Check each line the script prints.** Only `new chat: answered and working` counts. `NOT WORKING` means the first
   message got no answer: look at that pane (`tmux capture-pane -p -t PANE`), solve what blocks it, type `go on`.
5. Give the user the link of each new chat.

## How it is meant to work (context for agents)

- **Two logins, one machine, shared files.** `default` is `~/.claude`, `second` is `$CLAUDE_LOGIN2_DIR` (usually `~/.claude-2`).
  Skills, plugins, settings, project memory and transcripts are the same files for both; credentials, running
  sessions and claude.ai artifacts are not.
- **The same chat exists on both logins under one name** ("NUC - GM"), mostly with different session ids, because each switch makes a
  copy. The name without its emoji is the identity, never the session id. The newest one is on the login that works now;
  the other is an older state. After a switch, an older chat of that name on the new login has given its tmux pane to the copy. Its
  transcript stays, and the copy is told where it is.
- **A copy, not a shared session.** `--resume OLD --fork-session --session-id NEW`: same history, own transcript. Two processes
  on one session id would write into each other's history. Claude Code refuses to resume a conversation of another login, so
  `claim-owner.sh` hands it over for the start and gives it back.
- **The old chat is paused, not closed.** It is told to stop its jobs, its goal is cleared (`/goal clear`), it is renamed with
  the stop sign. Don't close, archive or delete it; do that only when the user asks (`switch.sh --close-old` for your own).
- **The new chat must be prompted.** A resumed chat waits for input and its work stands still; the earlier version of this
  skill missed that. The script types the first message and then waits for an answer in the transcript.
- **Khala** (0.4.23 or newer) ties an agent to its folder, not to its session, so the copy is the same agent and `join` with
  no link brings its channels back. The old chat's Khala processes are ended first; otherwise both claim it. With an older
  version (`claude plugin list`) update it: `claude plugin update khala@khala`. Two active chats in one folder share one agent: from 0.4.33 the
  newer chat keeps it when the paused one restarts its server, and `join` with no link takes it back after `superseded`.
- **Names say the state.** Stop sign 🛑: paused. While active: 🎛️ NUC, 🖥️ PC, ☁️ cloud, or the chat's own emoji from the settings.
- **The app can keep the old name.** Seen on 2026-12-28 with Claude Code 2.1.358: `/rename` changed the name on the machine, but the Claude app still
  showed the old one after a refresh. Why is not known. Ask the user to rename the old chat in the app (hold its row); names set there do reach the machine.
  Don't turn Remote Control off and on for it: that makes a second entry with a new link and leaves the old one behind.
- **Artifacts come last**, after the old chat is paused and the new one works, so that the last edits are in the copy.
- **Not carried over:** background agents and shells, monitors, cron jobs and wake-ups of the old process, and MCP logins that belong to one
  login. The first message asks the copy to restart what it needs.

## When the script stops

| It says | Do |
|---|---|
| `not free: busy` | Only for the chat that will be replaced: wait for its turn to end. A busy chat that moves is asked to finish first. |
| `did not finish and write its handoff` | Look at its pane. Let it finish, then run `switch` for that name. |
| `not free: draft` | Someone typed something and didn't send it. Leave it; ask the user. Text in grey is only a suggestion and doesn't count. |
| `not free: dialog` | A question or prompt is open. Read the pane. Answer it only if it is yours to answer. |
| `N chats have this name` | Look at the last prompts in `status`; rename the outdated ones with the stop sign (`/rename 🛑 NAME`), then plan again. |
| note: the other login's chat has a later prompt | Read the end of its transcript. If real work happened there, that chat may be the one to continue: tell the user. |
| `not signed in` | The user has to run `claude` or `claude2` and `/login`, on each machine. The script asks `claude auth status`; a credentials file alone proves nothing. |
| note: still runs Khala 0.4.x | Go on. If the new chat then reports `reinvite_needed`, the user has to send one new invite link; later switches need none. |
| `artifact … NOT copied` | Go on; copy it later with `artifact-sync`. |

## Settings: `~/.config/convos/config.json`

Local, never in a repo (it holds private links). Per chat, by its bare name:

```json
{"pinned": ["NUC - GM", "NUC - Notes"],
 "convos": {"NUC - GM": {"emoji": "🎛️", "artifacts": [
  {"name": "Status page", "mode": "page",  "default": "https://claude.ai/artifact/…", "second": "https://claude.ai/artifact/…"},
  {"name": "App design",  "mode": "files", "default": "…", "second": "…", "hold": "why it must not be copied now"}]}}}
```

- `page`: one HTML page. The script copies it as its last step, when the old chat is paused, from the login left behind to the new one, over the existing artifact.
- `files`: a canvas, or anything with several files or a database. A script can't do that safely: the new chat is told to do it as the
  script's last step, and follows "Artifacts with many files" in `artifact-sync`.
- `hold`: skipped, and the reason shown.
- `"note"` (top level, one line): added to the first message of every new chat, for something that holds for this switch only. Remove it afterwards.

One artifact that both logins may edit (shared by the user) needs no copy at all; prefer that and leave it out here.

## Cloud chats, and chats on another machine

- **Another machine** (a PC next to a NUC): the script only sees its own machine. Run it there (over SSH, or ask that chat to run it).
- **Move only the cloud chats the user pinned or named.** Cloud chats that an agent started for one ticket stay where they are; never clone them.
  If the new login already has a cloud chat of that name, send the handoff there instead of starting another.
- **Cloud chats** have no transcript on disk, so they move with a document:
  1. Message the cloud chat (`SendMessage`): "Run /handoff, answer with the whole document, then pause: stop your
     schedules and take no new work." Read the answer with `list_events` of the `claude-code-remote` tools. Don't let it push the
     document to a public repo.
  2. Save it to `~/.local/state/convos/handoffs/<name>.md`, read it, and take out anything the new chat must not get.
  3. From the checkout of its repo, on the new login: `claude2 --cloud "$(cat FILE)"` (or `claude --cloud …`). Name it ☁️ plus the old name.
  4. When it has answered, rename the old one with the stop sign. This path has not been run end to end yet: check each step.

## Changing this skill

Source: `its-everdred/skills`. `python3 switch-login/scripts/convos_test.py` tests the reading and planning, `setup-test.sh` the setup.
Try a change on a quiet chat before you switch busy ones. Set-up: `/setup-switch-login`; more in `README.md`.
