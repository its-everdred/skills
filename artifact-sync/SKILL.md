---
name: artifact-sync
description: Copy a Claude artifact (claude.ai/artifact URL) between two Claude logins, creating a new artifact or overwriting an existing one. Use for requests like "copy the X artifact from account A to account B". Builds on the artifact-bridge skill.
version: 1.2.0
---

# Purpose
Artifacts belong to one Claude login. This skill copies one from any login to any other. The page HTML moves between local files and never enters this conversation.

# Rules
- **Claude runs the script itself with the Bash tool.**
- **Never delete an artifact**, on either account. Tell the user to delete artifacts themselves.
- **Never guess accounts.** An account is `default` or the config dir of a Claude login (for example `~/.claude2`). If you cannot map a name to one of those, ask.
- **Bridge only the sides that need it.** If this session has an Artifact tool and one side is its own login, use that tool for that side.
- **Only the main page is copied.** Files beside `index.html` (images, CSV, scripts) are not.
- **Copy to a new artifact by default.** Use `--update` only when the user names an existing destination artifact.
- **Do not retry a write after a timeout** until a list on the destination account shows whether it already exists.
- Requires the `artifact-bridge` skill. Do not edit global config or permission settings.

# Script
`scripts/artifact-sync.sh` in this skill's directory. Each subcommand is one bridge leg. Set the Bash tool timeout to 330000 ms or more per leg (660000 ms for `copy`).

```bash
artifact-sync.sh read  --account ACCOUNT --out FILE URL
artifact-sync.sh write --account ACCOUNT [--update URL] FILE
artifact-sync.sh copy  --from ACCOUNT --to ACCOUNT [--update URL] URL
```

Exit 0 success, 1 bridge failure (reason on stderr), 2 usage error.

# Steps

### 1. Resolve the directive
Source account, destination account, and the artifact (URL, or title). For a title, list on the source account first and take the URL. If several match, ask. List with the shared helper:
`bash -c 'source <skills>/artifact-bridge/scripts/artifact-bridge-lib.sh && artifact_bridge ACCOUNT "list my 20 most recent artifacts (title and url only)"'` (run it from a directory that account trusts, and note the server returns last-updated times, not created times)

### 2. Pick the route
Check whether this session has a working Artifact tool and which login it runs on. Then for each side:

| Side | Read the source | Write the destination |
|---|---|---|
| Is this session's login | Session's Artifact tool, save to a file | Session's Artifact tool, from the file |
| Is another login | `artifact-sync.sh read --account A` | `artifact-sync.sh write --account B` |

If both sides are other logins, or the session has no Artifact tool, run `copy`. With `--update`, read the destination first, then publish over it.

### 3. Report
Give the resulting URL and one line: what was copied, from which account to which. On exit 1 report the exact stderr. "failed to start helper" means that account has no Artifact-capable login or its directory is untrusted: see artifact-bridge. "Login reached its time limit" means that account needs `/login` again: ask the user.

# Shared code
`artifact-bridge/scripts/artifact-bridge-lib.sh` exposes `artifact_bridge <account> <bridge args>`. Source it from any skill that needs an Artifact action on a chosen account.
