#!/usr/bin/env bash
# Mark a saved conversation as owned by one account, so it can be resumed there.
# Claude Code writes "session-owner" records into each transcript and refuses
# to resume a conversation another account owns: it shows a "This session
# belongs to another account" dialog, which a user on the Claude app cannot
# answer. The newest record wins, so appending one for the account that is about
# to resume lets the resume go through.
#
# Usage: claim-owner.sh SESSION_ID default|second
# Claude writes its own record as a session exits, so a claim made while a
# session on another account still runs holds only until that session ends.
set -euo pipefail
id=${1:?session id}
case "${2:-}" in
  default) cfg="$HOME/.claude.json" ;;
  second) cfg="${CLAUDE_LOGIN2_DIR:?set CLAUDE_LOGIN2_DIR}/.claude.json" ;;
  *) echo "usage: claim-owner.sh SESSION_ID default|second" >&2; exit 2 ;;
esac
case "$id" in *[!A-Za-z0-9-]*) echo "claim-owner: invalid session id" >&2; exit 2 ;; esac
command -v jq >/dev/null || { echo "claim-owner: jq is required" >&2; exit 1; }
[ -f "$cfg" ] || { echo "claim-owner: no config at $cfg" >&2; exit 1; }
acct=$(jq -r '.oauthAccount.accountUuid // empty' "$cfg")
org=$(jq -r '.oauthAccount.organizationUuid // empty' "$cfg")
[ -n "$acct" ] || { echo "claim-owner: that account is not logged in" >&2; exit 1; }
# The two profiles may share one projects folder (a symlink) or keep their own.
for t in "$HOME"/.claude/projects/*/"$id.jsonl" "${CLAUDE_LOGIN2_DIR:-/nonexistent}"/projects/*/"$id.jsonl"; do
  [ -f "$t" ] || continue
  last=$(grep -F '"type":"session-owner"' "$t" | tail -n1 | jq -r '.accountUuid // empty' 2>/dev/null || true)
  [ "$last" = "$acct" ] && continue
  jq -cn --arg a "$acct" --arg o "$org" --arg s "$id" \
    '{type:"session-owner",accountUuid:$a,organizationUuid:$o,via:"login",sessionId:$s}' >>"$t"
done
