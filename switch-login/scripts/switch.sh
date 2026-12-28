#!/usr/bin/env bash
# Move this chat to the other Claude login: switch.sh [rc|no-rc]. Everything else is in convos.py (see SKILL.md).
#   switch.sh --close-old   stops this session. Only after the user confirmed the new one and asked for this one to end.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
case "${1:-}" in
  ""|rc) exec python3 "$here/convos.py" switch --self ;;
  no-rc) exec python3 "$here/convos.py" switch --self --no-rc ;;
  --close-old)
    pid="${CLAUDE_PID:?not inside a Claude Code session}"
    case "$pid" in *[!0-9]*|0|1) echo "switch-login: invalid CLAUDE_PID" >&2; exit 1 ;; esac
    echo "Closing this session; the conversation goes on in the new one."
    # Detached and delayed so this tool call returns before claude is stopped. macOS has no setsid.
    python3 -c 'import os, signal, sys, time
if os.fork() == 0:
    os.setsid(); [os.close(fd) for fd in (0, 1, 2)]; time.sleep(1); os.kill(int(sys.argv[1]), signal.SIGTERM)' "$pid" ;;
  *) echo "usage: switch.sh [rc|no-rc] | switch.sh --close-old" >&2; exit 2 ;;
esac
