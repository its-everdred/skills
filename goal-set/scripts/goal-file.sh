#!/usr/bin/env bash
# Durable goal file for agent sessions: ~/.local/state/goals/<name>.md holds the current goal,
# <name>.history.md every goal ever set or cleared, newest last, each dated.
#   goal-file.sh set <name> [--by <who>] < goal.md   # replace the current goal (text on stdin)
#   goal-file.sh show <name>                         # print it (silent when none; for hooks)
#   goal-file.sh clear <name> [--by <who>]
set -euo pipefail
dir="${GOALS_DIR:-$HOME/.local/state/goals}"
cmd="${1:-}"; name="${2:-}"
[ -n "$cmd" ] && [ -n "$name" ] || { sed -n '2,6p' "$0" >&2; exit 2; }
case "$name" in */*|.*) echo "bad name: $name" >&2; exit 2;; esac
by="unknown"; [ "${3:-}" = "--by" ] && by="${4:?--by needs a value}"
cur="$dir/$name.md"; hist="$dir/$name.history.md"; now="$(date -u +%FT%TZ)"
mkdir -p "$dir"
case "$cmd" in
  set)
    text="$(cat)"; [ -n "${text//[[:space:]]/}" ] || { echo "empty goal on stdin" >&2; exit 2; }
    printf '# Goal: %s\nSet %s by %s\n\n%s\n' "$name" "$now" "$by" "$text" > "$cur.tmp" && mv "$cur.tmp" "$cur"
    printf '\n## %s set by %s\n\n%s\n' "$now" "$by" "$text" >> "$hist"
    echo "goal set: $cur" ;;
  show) [ -f "$cur" ] && cat "$cur" || true ;;
  clear)
    [ -f "$cur" ] || { echo "no goal: $name"; exit 0; }
    printf '\n## %s cleared by %s\n' "$now" "$by" >> "$hist"; rm "$cur"; echo "goal cleared: $name" ;;
  *) sed -n '2,6p' "$0" >&2; exit 2 ;;
esac
