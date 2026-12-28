# switch-login

Run two Claude Code accounts on one machine and move a live session between them.

- `claude` runs the default account (`~/.claude`).
- `claude2` runs a second account from its own profile directory.
- An optional machine-local name exposes the same profile as `claude-<name>`.
- `/switch-login` moves this chat, named chats or all chats to the other account. Each
  gets a copy there that continues the newest conversation, is prompted to go on with the
  same goal, and has Remote Control on; the old chat stays open, paused and marked 🛑.

Both profiles share settings, skills, plugins, project memory and transcripts.
Each keeps its own credentials. Shell: bash or zsh.

## Setup

### 1 and 2. Run the installer

```sh
bash switch-login/scripts/setup.sh            # second profile in ~/.claude-2
bash switch-login/scripts/setup.sh ~/elsewhere   # or any directory
bash switch-login/scripts/setup.sh --name work   # also add claude-work
```

Or run `/setup-switch-login` in a Claude session. The script:

- creates the second profile and links the shared entries of `~/.claude` into it
  (`CLAUDE.md settings.json skills plugins projects todos file-history
  history.jsonl session-env shell-snapshots`; missing ones are skipped);
- installs or refreshes this skill (and the `new` skill, when it sits next to
  it) in `~/.claude/skills/`;
- backs up your rc file and adds two lines to it (`~/.zshrc` for zsh, otherwise
  `~/.bashrc`; pick one with `--rc FILE`).

It is safe to run twice. It refuses to change anything when a path it would
create already exists as something else, and prints what it found.
`bash switch-login/scripts/setup-test.sh` checks it against a temporary `HOME`.

Then open a new shell, run `claude2`, and `/login` with the second account.

#### By hand (what the script does)

```sh
P="$HOME/.claude-2"          # any directory; this is the second profile
mkdir -p "$P"
for f in CLAUDE.md settings.json skills plugins projects todos \
         file-history history.jsonl session-env shell-snapshots; do
  [ -e "$HOME/.claude/$f" ] && ln -s "$HOME/.claude/$f" "$P/$f"
done
cp -r switch-login ~/.claude/skills/
```

Do not link `.credentials.json`, `.claude.json` or `sessions/`: they stay private
to each profile. `projects` must be linked, or a switched session cannot find
its transcript.

Add to `~/.bashrc` or `~/.zshrc`, then open a new shell, run `claude2` and `/login`:

```sh
export CLAUDE_LOGIN2_DIR="$HOME/.claude-2"
export CLAUDE_LOGIN2_NAME="work" # optional: adds claude-work
source "$HOME/.claude/skills/switch-login/claude-login.sh"
```

(`claude-login.zsh` still works for existing `~/.zshrc` lines; it sources `claude-login.sh`.)

### 3. Check

- `type claude` and `type claude2` say they are functions ("shell function" in
  zsh, "function" in bash). If `CLAUDE_LOGIN2_NAME` is set, so does
  `type claude-<name>`.
- `claude2`, then `/status`, shows the second account.
- `python3 switch-login/scripts/convos.py status` lists the running chats of both
  accounts, and `plan --self` says what a switch would do.

## How it works

A running session cannot change account by itself: every session of a profile
reads the same credentials file. So `scripts/convos.py` starts
`claude --resume <id> --fork-session` under the other profile in tmux, through the
`new` skill's launcher, with the flags the session was started with. The fork has its
own session id, so two sessions never write the same transcript. `scripts/claim-owner.sh`
hands the conversation to the other account for the resume and then back. The script then
pauses the old chat and types the first message into the new one, and waits until its
transcript shows an answer. What it reads and decides is described in `SKILL.md`.

## Limits

- bash or zsh. The scripts need bash 4.4+; on macOS install it with
  `brew install bash` (they re-run themselves under Homebrew's bash), plus python3.
- Two accounts only.
- Chats must run in tmux: the script types into them.
- Only chats of this machine. Cloud chats move with `/handoff`.
