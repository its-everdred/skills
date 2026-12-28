#!/usr/bin/env bash
# Print the Claude conversation name for DIR (default: the current directory):
# "<emoji> <machine> - <project>", for example "🖥️ PC - Aiur" or "🎛️ NUC - GM".
# The emoji says the chat is active there; switch-login puts 🛑 on a paused one.
#
#   machine: $CLAUDE_MACHINE_LABEL, else PC on orangekid, NUC on a host whose
#            name contains "nuc", else the host name in capitals.
#   project: $CLAUDE_PROJECT_LABEL, else the repository's main checkout name
#            (a worktree under <repo>-worktrees/ names its repo), mapped below;
#            an unmapped name is used with its first letter in capitals.
# macOS ships bash 3.2; this script needs 4.4+ (mapfile, empty arrays under set -u).
if [ "$(( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] ))" -lt 404 ]; then
  for b in /opt/homebrew/bin/bash /usr/local/bin/bash; do [ -x "$b" ] && exec "$b" "$0" "$@"; done
  echo "$(basename -- "$0"): needs bash 4.4 or newer (on macOS: brew install bash)" >&2; exit 1
fi
set -euo pipefail

# GNU `realpath -m` (resolve, allowing missing parts); macOS's realpath has no -m.
abspath() { realpath -m -- "$1" 2>/dev/null || python3 -I -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$1"; }

dir=${1:-$PWD}

machine=${CLAUDE_MACHINE_LABEL:-}
if [ -z "$machine" ]; then
  host=$(hostname 2>/dev/null || cat /etc/hostname 2>/dev/null || echo host)
  host=${host%%.*}   # macOS adds .local
  case "${host,,}" in
    orangekid) machine=PC ;;
    *nuc*) machine=NUC ;;
    *) machine=${host^^} ;;
  esac
fi

project=${CLAUDE_PROJECT_LABEL:-}
if [ -z "$project" ]; then
  # The common git dir is the main checkout's .git, also from a worktree.
  common=$(git -C "$dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
  if [ -n "$common" ] && [ "$(basename -- "$common")" = .git ]; then
    repo=$(basename -- "$(dirname -- "$common")")
  else
    repo=$(basename -- "$(abspath "$dir")")
  fi
  case "${repo,,}" in
    aiur) project=Aiur ;;
    open-game-maker|uncle-kevins-game-maker-2000) project=GM ;;
    open-games) project=OG ;;
    khala) project=Khala ;;
    *) project=${repo^} ;;
  esac
fi

case "$machine" in NUC) mark='🎛️ ' ;; PC) mark='🖥️ ' ;; *) mark= ;; esac
printf '%s%s - %s\n' "$mark" "$machine" "$project"
