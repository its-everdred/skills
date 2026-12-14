#!/usr/bin/env bash
# Move this Claude Code chat into a window of a tmux session (default "claude",
# the one `claudes` uses), so it survives logout and sits with the other chats.
# Stops this process, then resumes the same conversation there on the same
# account, with this session's permission flags and Remote Control on.
#
# Usage: move.sh [SESSION]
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
case "$pid" in ''|*[!0-9]*) echo "move-chat: invalid CLAUDE_PID" >&2; exit 1 ;; esac
[ "$pid" -gt 1 ] || { echo "move-chat: invalid CLAUDE_PID" >&2; exit 1; }
session=${1:-claude}
launcher="$HOME/.claude/skills/new/scripts/new-chat.sh"
command -v tmux >/dev/null || { echo "move-chat: tmux is required" >&2; exit 1; }
[ -x "$launcher" ] || { echo "move-chat: needs the new skill ($launcher)" >&2; exit 1; }

if [ -n "${TMUX_PANE:-}" ] && [ "$(tmux display-message -p -t "$TMUX_PANE" '#S' 2>/dev/null)" = "$session" ]; then
  echo "This chat is already in the tmux session '$session'."
  exit 0
fi

runtime=${XDG_RUNTIME_DIR:-/tmp}
[ -d "$runtime" ] && [ -w "$runtime" ] || runtime=/tmp
dir=$(proc_cwd "$pid")
# Read the permission flags now, before the process is gone.
mapfile -t flags < <("$launcher" --print-flags "$pid")
log="$runtime/claude-move-$(printf '%s' "$id" | tr -c 'A-Za-z0-9_-' '_').log"

echo "Moving this chat to a window of the tmux session '$session' (tmux attach -t $session)..."
# Stop this process before resuming so two processes never write the same
# transcript. Detached and delayed so this tool call returns first.
detach bash -c 'sleep 1; kill -TERM "$1"; sleep 2; shift; exec "$@"' \
  _ "$pid" "$launcher" --resume "$id" --session "$session" "$dir" -- "${flags[@]}" >"$log" 2>&1 &
