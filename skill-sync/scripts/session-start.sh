#!/usr/bin/env bash
# SessionStart hook for Claude Code and Codex (both read the same JSON shape).
# Syncs the skills repo, then hands the new chat any skill changes as additional context.
# Things waiting on the user go in the todo app (todo skill), never chat-start reminders. Prints nothing when there's nothing to say.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
changes="$("$here/sync.sh" 2>/dev/null)"
ctx=""
if [ -n "$changes" ]; then
  ctx+="Skills repo synced ($HOME/github/skills); these skills changed and are available from the next chat: $(echo "$changes" | paste -sd, - | sed 's/,/, /g')."$'\n'
fi
[ -z "$ctx" ] && exit 0

python3 -I -c 'import json,sys; print(json.dumps({"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":sys.stdin.read()}}))' <<<"$ctx"
