#!/usr/bin/env bash
#
# artifact-sync.sh - move a Claude artifact between logins. Each subcommand is one bridge leg.
#
#   read  --account ACCOUNT --out FILE URL                 save the artifact at URL into FILE
#   write --account ACCOUNT [--update URL] FILE            publish FILE as a new artifact (or over URL)
#   copy  --from ACCOUNT --to ACCOUNT [--update URL] URL   read from one account, write to the other
#
# ACCOUNT is "default" or the config dir of a Claude login (for example ~/.claude2).
# A side that is the login this session already runs on can use the session's own Artifact
# tool instead. Call read or write only for the side that needs a bridge. copy bridges both sides.
# Output: read prints the saved path, write and copy print the resulting URL. Page HTML never prints.
# Exit:   0 success, 1 bridge failure, 2 bad usage

set -euo pipefail
# shellcheck source=../../artifact-bridge/scripts/artifact-bridge-lib.sh
source "$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" && pwd)/../../artifact-bridge/scripts/artifact-bridge-lib.sh"

FROM="" TO="" ACCOUNT="" OUT="" UPDATE_URL="" WORK_DIR=""
POSITIONAL=""

usage() {
  echo 'usage: artifact-sync.sh read --account ACCOUNT --out FILE URL | write --account ACCOUNT [--update URL] FILE | copy --from ACCOUNT --to ACCOUNT [--update URL] URL' >&2
  exit 2
}

parse_flags() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --from) [ $# -ge 2 ] || usage; FROM="$2"; shift 2 ;;
      --account) [ $# -ge 2 ] || usage; ACCOUNT="$2"; shift 2 ;;
      --to) [ $# -ge 2 ] || usage; TO="$2"; shift 2 ;;
      --out) [ $# -ge 2 ] || usage; OUT="$2"; shift 2 ;;
      --update) [ $# -ge 2 ] || usage; UPDATE_URL="$2"; shift 2 ;;
      -*) usage ;;
      *) break ;;
    esac
  done
  [ $# -eq 1 ] || usage
  POSITIONAL="$1"
}

publish_instruction() {
  local file_name="$1"
  if [ -n "$UPDATE_URL" ]; then
    echo "first read $UPDATE_URL, then publish $file_name to that same url, and return the URL"
  else
    echo "publish $file_name as a new artifact, icon page, and return the URL"
  fi
}

read_page() {
  local account="$1" url="$2" file="$3"
  artifact_bridge "$account" -o "$file" "read $url and answer with its full raw HTML and nothing else" >&2
  echo "$file"
}

write_page() {
  local account="$1" file="$2"
  [ -r "$file" ] || { echo "artifact-sync: cannot read $file" >&2; exit 2; }
  artifact_bridge "$account" -f "$file" "$(publish_instruction "$(basename "$file")")"
}

copy_page() {
  [ "$FROM" != "$TO" ] || { echo "artifact-sync: --from and --to are the same account" >&2; exit 2; }
  WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/artifact-sync.XXXXXX")"
  trap 'rm -rf "$WORK_DIR"' EXIT
  read_page "$FROM" "$1" "$WORK_DIR/page.html" >/dev/null
  write_page "$TO" "$WORK_DIR/page.html"
}

main() {
  [ $# -ge 1 ] || usage
  local command="$1"
  shift
  parse_flags "$@"
  case "$command" in
    read) [ -n "$ACCOUNT" ] && [ -n "$OUT" ] || usage; read_page "$ACCOUNT" "$POSITIONAL" "$OUT" ;;
    write) [ -n "$ACCOUNT" ] || usage; write_page "$ACCOUNT" "$POSITIONAL" ;;
    copy) [ -n "$FROM" ] && [ -n "$TO" ] || usage; copy_page "$POSITIONAL" ;;
    *) usage ;;
  esac
}

main "$@"
