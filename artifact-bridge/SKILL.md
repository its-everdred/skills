---
name: artifact-bridge
description: Read, create, list or update Claude artifacts (claude.ai/artifact URLs) from a session that cannot use the Artifact tool, such as one routed through an API gateway. Use when the Artifact tool is missing or fails with a login or apiKeyHelper error. WebFetch cannot read artifacts.
version: 1.0.0
---

# Purpose
Artifacts need a Claude login. Sessions routed through a gateway (OpenRouter, a proxy, Bedrock, Vertex) often have no Artifact tool. This skill bridges the gap: one script starts a background session on a login that has the tool, the session performs one Artifact action and writes the result to a file, and the script stops and deletes the session.

# Rules
- **Claude runs the script itself with the Bash tool.** The user sets up and tears down nothing.
- **Never delete an artifact.** The script denies the Artifact delete action in the helper's permissions. Tell the user to delete artifacts themselves.
- **Return summaries or named sections by default.** Artifact text re-enters this conversation and the model provider's servers. Read full content only when the task needs it (editing) or the user named the artifact.
- **One script call per Artifact action.** Each helper session is new and has no memory of earlier calls.
- **Use this skill instead of the Artifact tool in a gateway session.** If the tool already failed with a login or `apiKeyHelper` error, do not follow its fix steps (unsetting `apiKeyHelper` or running `/login` would break the gateway setup). Run the script.
- **Do not edit global config, `CLAUDE.md`, or permission settings.**

# Script
`scripts/artifact-bridge.sh` in this skill's directory.

```bash
artifact-bridge.sh [-f INPUT_FILE]... [-o OUTFILE] "<instruction>"
```

- `-f` gives the helper a local file to read (repeatable). Refer to it by file name in the instruction. The helper cannot read any other file.
- Without `-o` the answer prints to stdout. With `-o` the answer must be a complete HTML document. It is saved to OUTFILE and the script prints its size.
- Exit 0 is success. Exit 1 is a helper failure or timeout, with the reason on stderr. Exit 2 is a usage error.
- A run takes 8 to 60 seconds. The timeout is 300 seconds. **Set the Bash tool timeout to 330000 ms or more.**
- Pass the instruction as one quoted argument. Use single quotes when it contains double quotes.
- Env: `ARTIFACT_BRIDGE_CONFIG_DIR` is the config dir of the Artifact-capable login (default: the default config dir).

Example: `artifact-bridge.sh -f page.html 'publish page.html as a new artifact, icon page, and return the URL'`

# Steps

### 1. Pick the action
Match the request to create, read, list or update. If the request names an artifact by title only, list first and take the URL from the result. If several titles match, ask the user which one.

### 2. Run the action
- **List:** `"list my N most recent artifacts (title and url only)"`.
- **Read:** `"read <url> and summarize it in 10 lines or fewer"`. For one section: `"read <url> and return the section titled X"`.
- **Create:** write the page to a local HTML file with a 2 to 4 word `<title>`. Run with `-f <file>` and `"publish <file name> as a new artifact, icon page, and return the URL"`.
- **Update:** run with `-o <path>` and `"read <url> and answer with its full raw HTML and nothing else"`. Edit that local file. Then run with `-f <path>` and `"first read <url>, then publish <file name> to that same url, and return the URL"`. The helper must read before it publishes.
- **After a timeout:** never retry a create or update until a list shows whether it already happened.

### 3. Report
- Give the artifact URL and one line on what changed. For an update, check that the returned URL equals the input URL.
- On exit 1, report the exact stderr. Retry a read or list once. Retry nothing else.
- "failed to start helper" means no Artifact-capable login is available, or the current directory is not trusted by that login. The user should run `claude` once in that directory with the Artifact-capable login and accept the trust prompt, or set `ARTIFACT_BRIDGE_CONFIG_DIR` to that login's config dir.
