---
name: switch-login
description: Move this Claude Code session to the other Claude account, leaving other sessions alone. Use when the user runs /switch-login, or when the user has asked you to switch logins (now, or once a condition such as a usage threshold is met). You can run it yourself; you do not need the user to type the command.
---

# Switch login

Agents can and should run this themselves when the user asked for a switch (directly or at a condition like "at 98% usage"). Don't tell the user to type /switch-login: invoke this skill. Write any handoff the user asked for before switching.

1. Run:

   ```
   bash ~/.claude/skills/switch-login/scripts/switch.sh [no-rc]
   ```

   It opens a copy of this conversation (`--resume --fork-session`, new session id)
   in a new tmux session on the other account (`claude` = default profile; `claude2` =
   the profile in `$CLAUDE_LOGIN2_DIR`; transcripts are shared), with Remote Control
   on unless you pass `no-rc`, and prints its `name:`, `remote:` link and `attach:`
   command. This session stays open: nothing is closed or killed. An unfinished
   `/goal` comes along, and the new session is told to keep working toward it, so
   do no further work here. If it prints a command instead (no tmux or no `new`
   skill), show that command in a code block for the user to run in another terminal.

2. Confirm with the user before anything ends. Show the new session's name and
   Remote Control link (or the `attach:` command with `no-rc`), and ask whether they
   can see it and it answered. Use AskUserQuestion with the options "Works, close
   this chat", "Works, keep this chat open" and "Doesn't work"; in a headless
   session ask the same as a plain question and end your turn.

3. Only on "Works, close this chat":

   ```
   bash ~/.claude/skills/switch-login/scripts/switch.sh --close-old
   ```

   then end your turn with one short line. On "keep open", leave this session
   running and idle. On "Doesn't work", stay here, say what the script printed, and
   carry on in this session; nothing was lost.

The new session keeps the conversation name, or gets `<machine> - <project>` (for
example `PC - Aiur`) from the `new` skill's `scripts/convo-name.sh`. When
`CLAUDE_LOGIN2_NAME` is set, `claude-$CLAUDE_LOGIN2_NAME` is a named command for
the same second profile; this machine-local variable is the source of truth for
the account name.

Setup: run `/setup-switch-login`, or `scripts/setup.sh`. See `README.md` in this directory.
