#!/usr/bin/env bash
# Shared helpers for skills that call artifact-bridge. Source this file, do not run it.
#   artifact_bridge <account> <artifact-bridge args...>
# <account> is "default" (the default login) or the config dir of another Claude login.

# Resolve the bridge script: env override, then the sibling in this repo, then the installed skill.
artifact_bridge_script() {
  local here="" candidate
  # BASH_SOURCE is empty when a non-bash shell sources this file, so skip the sibling lookup then.
  [ -n "${BASH_SOURCE[0]:-}" ] && here="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")" && pwd)"
  for candidate in "${ARTIFACT_BRIDGE_SCRIPT:-}" "${here:+$here/artifact-bridge.sh}" "$HOME/.claude/skills/artifact-bridge/scripts/artifact-bridge.sh"; do
    [ -n "$candidate" ] && [ -x "$candidate" ] && { echo "$candidate"; return 0; }
  done
  echo "artifact-bridge script not found. Set ARTIFACT_BRIDGE_SCRIPT." >&2
  return 1
}

# Run one bridge action as the given account.
artifact_bridge() {
  local account="$1" script
  shift
  script="$(artifact_bridge_script)" || return 1
  if [ "$account" = "default" ]; then
    env -u ARTIFACT_BRIDGE_CONFIG_DIR "$script" "$@"
  else
    ARTIFACT_BRIDGE_CONFIG_DIR="${account/#\~/$HOME}" "$script" "$@"
  fi
}
