#!/usr/bin/env bash
# Open this conversation on the other Claude account, leaving this session open.
# A running session cannot change account alone (all sessions of a profile share
# one credentials file), so this starts a copy of the conversation
# (--resume --fork-session, with a new session id) in a new tmux session on the
# other account, through the `new` skill's launcher, and prints its name and
# Remote Control link. This session keeps running until the user has confirmed
# the new one works; then `switch.sh --close-old` stops it.
#
# Usage: switch.sh [rc|no-rc] | switch.sh --close-old
#   The new session starts with Remote Control on ("rc", the default), so the
#   user can check it from the Claude app; "no-rc" turns that off.
#   --close-old stops this session. Run it only after the user confirmed the new
#   session works and asked for this one to end.
#
# Claude Code restores an unfinished /goal from the transcript on resume, but
# the resumed session then waits for input. When a goal is active, the new
# session is started with a message so it keeps working toward the goal.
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

rc=()
case "${1:-}" in
  ""|rc) ;;
  no-rc) rc=(--no-rc) ;;
  --close-old)
    echo "Closing this session; the conversation goes on in the new one."
    # Detached and delayed so this tool call returns before claude is stopped.
    detach sh -c 'sleep 1; kill -TERM "$1"' _ "$pid" >/dev/null 2>&1 &
    exit 0 ;;
  *) echo "usage: switch.sh [rc|no-rc] | switch.sh --close-old" >&2; exit 2 ;;
esac

# The goal is active when the last goal_status record is neither met nor failed.
goal=
transcript=$(ls "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$id.jsonl" 2>/dev/null | head -n1 || true)
if [ -n "$transcript" ] && command -v jq >/dev/null; then
  last=$(grep -F '"goal_status"' "$transcript" \
    | jq -c 'select(.type == "attachment" and .attachment.type == "goal_status") | .attachment' 2>/dev/null \
    | tail -n1 || true)
  [ -n "$last" ] && [ "$(jq -r '(.met or .failed) | not' <<<"$last")" = true ] &&
    goal=1
fi

if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then this=second other=default; else this=default other=second; fi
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

claim="$(dirname -- "${BASH_SOURCE[0]}")/claim-owner.sh"
new=$(cat /proc/sys/kernel/random/uuid 2>/dev/null || uuidgen | tr 'A-Z' 'a-z')
msg="Opened on the $other account by /switch-login, as a copy of the conversation; the old session stays open until the user confirms this one works. Reply with one short line saying you are ready.${goal:+ Then continue working toward the active goal.}"

launcher="$HOME/.claude/skills/new/scripts/new-chat.sh"
if ! command -v tmux >/dev/null || [ ! -x "$launcher" ]; then
  if [ "$other" = default ]; then cmd=claude; else cmd=claude2; fi
  echo "No tmux or new skill here. In another terminal run:"
  echo "  $claim $id $other && $cmd --resume $id --fork-session"
  exit 0
fi
mapfile -t flags < <("$launcher" --print-flags "$pid")
flags+=(--fork-session --session-id "$new" "$msg")
# Claude Code refuses to resume a conversation another account owns: hand it to
# the other account for the resume, then give it back, so this session keeps
# working. The copy has its own id, owned by the other account.
"$claim" "$id" "$other" || echo "switch-login: could not hand the conversation to the $other account" >&2
st=0
"$launcher" --account "$other" --resume "$id" "${rc[@]}" "$dir" -- "${flags[@]}" || st=$?
"$claim" "$id" "$this" || echo "switch-login: could not give the conversation back to the $this account" >&2
"$claim" "$new" "$other" 2>/dev/null || true
echo "session id: $new"
exit "$st"
