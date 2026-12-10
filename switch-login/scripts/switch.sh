#!/usr/bin/env bash
# Restart this session on the other Claude account. A running session cannot
# change account alone (all sessions of a profile share one credentials file),
# so this asks the `claude` shell wrapper (claude-login.sh) to resume it under
# the other profile, then stops the current process.
#
# Usage: switch.sh [rc|no-rc]
#   The resumed session starts with Remote Control on when this session has it
#   on (CLAUDE_CODE_BRIDGE_SESSION_ID is set), or when "rc" is passed. "no-rc"
#   turns that off.
#
# Claude Code restores an unfinished /goal from the transcript on resume, but
# the resumed session then waits for input. When a goal is active, the resumed
# session is started with a message so it keeps working toward the goal.
#
# If the session was not started through the wrapper, it is relaunched in a new
# tmux session on the other account (with Remote Control on) instead, so this
# also works when the user is driving the session remotely from the Claude app.
# macOS ships bash 3.2; this script needs 4.4+ (mapfile, empty arrays under set -u).
if [ "$(( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] ))" -lt 404 ]; then
  for b in /opt/homebrew/bin/bash /usr/local/bin/bash; do [ -x "$b" ] && exec "$b" "$0" "$@"; done
  echo "$(basename -- "$0"): needs bash 4.4 or newer (on macOS: brew install bash)" >&2; exit 1
fi
set -euo pipefail
umask 077

# Run a command in a new session so it outlives this claude process. macOS has no setsid.
detach() {
  if command -v setsid >/dev/null; then setsid "$@"
  else python3 -I -c 'import os, sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' "$@"; fi
}
# Working directory of PID: /proc on Linux, lsof on macOS, else ours.
proc_cwd() {
  local d
  d=$(readlink "/proc/$1/cwd" 2>/dev/null) || d=$(lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p') || d=
  if [ -n "$d" ]; then printf '%s\n' "$d"; else pwd; fi
}

id="${CLAUDE_CODE_SESSION_ID:?not inside a Claude Code session}"
pid="${CLAUDE_PID:?not inside a Claude Code session}"
case "$pid" in ''|*[!0-9]*) echo "switch-login: invalid CLAUDE_PID" >&2; exit 1 ;; esac
[ "$pid" -gt 1 ] || { echo "switch-login: invalid CLAUDE_PID" >&2; exit 1; }
runtime=${XDG_RUNTIME_DIR:-/tmp}
[ -d "$runtime" ] && [ -w "$runtime" ] || runtime=/tmp

rc=
case "${1:-}" in
  rc) rc=rc ;;
  no-rc) rc= ;;
  "") [ -n "${CLAUDE_CODE_BRIDGE_SESSION_ID:-}" ] && rc=rc ;;
  *) echo "usage: switch.sh [rc|no-rc]" >&2; exit 2 ;;
esac

# The goal is active when the last goal_status record is neither met nor failed.
goal=
transcript=$(ls "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$id.jsonl" 2>/dev/null | head -n1 || true)
if [ -n "$transcript" ] && command -v jq >/dev/null; then
  last=$(grep -F '"goal_status"' "$transcript" \
    | jq -c 'select(.type == "attachment" and .attachment.type == "goal_status") | .attachment' 2>/dev/null \
    | tail -n1 || true)
  [ -n "$last" ] && [ "$(jq -r '(.met or .failed) | not' <<<"$last")" = true ] &&
    goal="Resumed on the other account by /switch-login. Continue working toward the active goal."
fi

if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then other=default; else other=second; fi
dir=$(proc_cwd "$pid")

# This folder is trusted on this account (the session runs in it), so carry that
# over: otherwise the resumed session stops at the folder-trust prompt, which a
# user on the Claude app cannot answer.
if [ "$other" = default ]; then cfg="$HOME/.claude.json"; else cfg="${CLAUDE_LOGIN2_DIR:-}/.claude.json"; fi
# ponytail: a session already running on that account may rewrite its config at the same moment; rare, and the cost is one prompt.
if [ -f "$cfg" ] && command -v node >/dev/null; then
  node -e '
    const fs = require("fs"), [cfg, dir] = process.argv.slice(1)
    const j = JSON.parse(fs.readFileSync(cfg, "utf8"))
    const p = (j.projects ||= {})[dir] ||= {}
    if (p.hasTrustDialogAccepted) process.exit(0)
    p.hasTrustDialogAccepted = true
    fs.writeFileSync(cfg + ".switch-tmp", JSON.stringify(j, null, 2), { mode: 0o600 })
    fs.renameSync(cfg + ".switch-tmp", cfg)
  ' "$cfg" "$dir" || echo "switch-login: could not mark $dir trusted on the $other account" >&2
fi

if [ -n "${CLAUDE_SWITCH_FILE:-}" ]; then
  printf '%s\n%s\n%s\n' "$id" "$rc" "$goal" >"$CLAUDE_SWITCH_FILE"
  echo "Restarting on the other account${rc:+ with Remote Control}${goal:+, continuing the goal}..."
  # Detached and delayed so this tool call returns before claude is stopped.
  # Claude writes its own owner record as it exits, so the claim for the other
  # account follows the exit. The wrapper claims too; this covers a shell that
  # loaded an older wrapper.
  detach sh -c 'sleep 1; kill -TERM "$1"; while kill -0 "$1" 2>/dev/null; do sleep 0.05; done
    "$2" "$3" "$4"' _ "$pid" "$HOME/.claude/skills/switch-login/scripts/claim-owner.sh" "$id" "$other" >/dev/null 2>&1 &
  exit 0
fi

# Not under the wrapper: relaunch in tmux on the other account.
launcher="$HOME/.claude/skills/new/scripts/new-chat.sh"
if ! command -v tmux >/dev/null || [ ! -x "$launcher" ]; then
  if [ "$other" = default ]; then cmd=claude; else cmd=claude2; fi
  echo "This session was not started through the wrapper. Exit and run: $cmd --resume $id"
  exit 0
fi
# Read this session's permission flags now, before the process is gone.
mapfile -t flags < <("$launcher" --print-flags "$pid")
[ -n "$goal" ] && flags+=("$goal")
log_id=$(printf '%s' "$id" | tr -c 'A-Za-z0-9_-' '_')
log="$runtime/claude-switch-$log_id.log"
if [ -n "${TMUX_PANE:-}" ] && tmux display-message -p -t "$TMUX_PANE" '' >/dev/null 2>&1; then
  # In tmux: resume in this same pane (respawn-pane -k stops this process first),
  # so the attached client stays attached instead of losing its pane.
  echo "Not started through the wrapper: resuming in this tmux pane on the $other account..."
  detach bash -c 'sleep 1; exec "$@"' \
    _ "$launcher" --account "$other" --resume "$id" --pane "$TMUX_PANE" "$dir" -- "${flags[@]}" >"$log" 2>&1 &
  exit 0
fi
echo "Not started through the wrapper: resuming in a new tmux session on the $other account with Remote Control, then stopping this one..."
# Stop this session before resuming so two processes never write the same transcript.
detach bash -c 'sleep 1; kill -TERM "$1"; sleep 2; shift; exec "$@"' \
  _ "$pid" "$launcher" --account "$other" --resume "$id" "$dir" -- "${flags[@]}" >"$log" 2>&1 &
