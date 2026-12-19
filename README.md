# skills

Personal [Claude Code](https://docs.claude.com/en/docs/claude-code) skills.

| Skill | Description | Dependencies |
|-------|-------------|--------------|
| [`architecture-doc`](./architecture-doc) | `/architecture-doc`: write an architecture document for a feature from a fixed template (Problem, Solution, Design, API, Build order, Open questions, Research) with diagrams, endpoint list, build-order graph and accordions, then publish it as a Claude artifact. Ships the template page as `assets/template.html`. | optional `artifact-bridge` skill |
| [`artifact-bridge`](./artifact-bridge) | Read, create, list or update Claude artifacts from a session that has no Artifact tool (for example one routed through an API gateway). A script starts a short-lived background session on a login that has the tool, runs one Artifact action, returns the result, and cleans up. Never deletes artifacts. | `claude` CLI · `jq` · `awk` |
| [`artifact-sync`](./artifact-sync) | `/artifact-sync`: copy a Claude artifact between two Claude logins (new artifact or overwrite), using the session's own Artifact tool for its own login and one `artifact-bridge` helper for the other. Page HTML moves through files and never enters the chat. | the `artifact-bridge` skill |
| [`black-october`](./black-october) | `/black-october`: runs the `security-audit` skill with the October 2026 incident context (PHP2Shell, Node.js, eMudhra, npm worms) and live sources to refresh it. | [`security-audit`](https://github.com/cloudflare/security-audit-skill) · `gh` · `curl` |
| [`branch-cascade`](./branch-cascade) | `/branch-cascade`: synchronize stacked branches or watch upstream changes. Rebase is the default recommendation; asks for rebase or merge before updating branches. Never merges PRs without separate authorization. | git · `gh` |
| [`build-order`](./build-order) | `/build-order`: plan → worker-ready ticket contracts and a typed dependency graph leveled into waves with a critical path, validated and filed in any tracker; renders a review page when the tracker has none. Tracker skills (e.g. `aiur-build`) layer on top. | compound-engineering (`ce-plan`, `ce-doc-review`) |
| [`full-review-audit`](./full-review-audit) | Multi-pass, multi-skill review of a codebase that compounds findings across passes, adversarially verifies them, and turns them into a prioritized, merge-conflict-minimized ticket backlog. For production-readiness / security / fund-safety hardening at a scale too large for one pass. | [compound-engineering](https://github.com/EveryInc/compound-engineering-plugin) · [engineering-skills + engineering-advanced-skills](https://github.com/alirezarezvani/claude-skills) · [ethskills](https://github.com/austintgriffith/ethskills) · [superpowers](https://github.com/anthropics/claude-plugins-official) · Claude Code built-in `/code-review` & `/security-review` |
| [`goal-set`](./goal-set) | `/goal-set`: sets a standing goal for this session or another one (a Claude Code peer, a cloud session, a Codex session) in a fixed shape (owner, outcome, done when, scope, standing rules, check-in). Uses the harness's native goal (Claude Code `/goal` and `SetGoal`, Codex `/goal` and `create_goal`) when there is one, always records it in `~/.local/state/goals/<name>.md` with a dated history (`scripts/goal-file.sh`), delivers peer goals by native message, Khala or `codex queue`, and requires a read-back. | bash · optional Khala |
| [`meta-improve`](./meta-improve) | `/meta-improve`, and hourly on its own silent listener (wakes the agent only after the user has written): reviews the last hour of work in any repo (pushback, iteration loops, taste, hiccups, manual steps), writes an hourly log for the record, and persists each lesson into the skill, script, memory or project rule that governs that step, under hard anti-bloat limits. | python3 · Claude Code background Bash |
| [`move-chat`](./move-chat) | `/move-chat`: moves this chat into a window of the `claude` tmux session (or a named one) on the same account, resuming the conversation with its permission flags and Remote Control on, so it survives logout. | `tmux` · the `new` skill · on macOS bash 4.4+ and python3 |
| [`new`](./new) | `/new open a new chat in ../folder` (optionally "with my other account"): starts Claude in that folder inside tmux on either account, inheriting the calling session's permission flags, with Remote Control on so it shows up in the Claude app, and opens a terminal window when there is a desktop. Also ships `claudes`, which opens a fixed set of chats (from a machine-local list) as windows of one tmux session. | `tmux` · Linux or macOS (bash 4.4+, python3) · optional `gnome-terminal` (Terminal.app on macOS) |
| [`pr-monitor`](./pr-monitor) | Watch a GitHub pull request URL for new review feedback while a developer is actively reviewing, then surface new comments quickly for follow-up changes. | `gh` · `jq` |
| [`publish-mobile-app`](./publish-mobile-app) | Bootstrap an app-agnostic set of deploy/screenshot scripts into an Expo React Native + web project and run the full lifecycle of publishing a mobile app to both the Apple App Store (TestFlight) and Google Play — iOS/Android setup + upload, store screenshots, and version bumps. App identity is derived at runtime from `app.json`/`.env`. | `expo`/`eas` CLI · `xcodebuild` · `keytool` · `sips` · Playwright · `jq`/`node` |
| [`research-spike`](./research-spike) | `/research-spike`: brainstorm → plan with the user (clarifications one at a time), hand off to a build-order skill, then a parallel brainstorm → plan deep dive on every ticket, woven into specs a weaker implementer can follow. | compound-engineering (`ce-brainstorm`, `ce-plan`) |
| [`remind`](./remind) | `/remind`: keeps `~/remind.md`, a checklist of commands to run on this machine (command, reason, optional due date, and a link back to the chat that added it, so a later agent can read that chat's log). Every new Claude Code or Codex chat surfaces the due items through the `skill-sync` hook. | the `skill-sync` hook |
| [`setup-switch-login`](./setup-switch-login) | `/setup-switch-login`: creates the second profile, links shared entries, installs the skill, and adds the wrapper to your shell rc. An optional machine-local name exposes `claude-<name>` alongside `claude2`. | bash (4.4+; on macOS `brew install bash`) · the `switch-login` skill |
| [`skill-sync`](./skill-sync) | Links every skill in this repo into `~/.claude/skills`, `~/.codex/skills` and `~/.agents/skills`, installs the pinned `shared` external skills, and installs a SessionStart hook in both so each new chat pulls the repo and links new skills. Set up a machine once with `skill-sync/scripts/install.sh`. | bash · git · python3 · Claude Code and/or Codex |
| [`status-report`](./status-report) | `/status-report`: a status report since the last one, written at three horizons (now; the current milestone; a roadmap timeline that keeps parked work in view), with numbered one-line questions (`1 yes 2 B 3 punt`). Every report is appended to one page (a Claude Artifact, a Codex site, or a static folder) with a report picker, history table, search across every report, and copy-as-text per section. | `gh` (optional) |
| [`standup`](./standup) | `/standup`: writes the briefing a voice model uses to interview you (one-minute summary, verifiable status, problems with fixes, 5–7 ranked questions with recommendations), merges the halves from every agent that owns part of the work, publishes a mobile page with a copy button plus a visual board (screenshots, progress bars, diagrams) to glance at during the call, and turns the voice model's return notes into ticket updates. | python3 · an artifact or static page host |
| [`steam-deck-wow`](./steam-deck-wow) | One-line setup for World of Warcraft (WoW: Forever, Retail, Classic) on a Steam Deck, run in Konsole with no Claude and no git sign-in: `curl -sL is.gd/deckwow \| bash`. Installs GE-Proton, adds Battle.net as a Steam shortcut with the compat tool, applies Deck tuning, and installs addons (ConsolePort, Questie, DBM, …) from GitHub releases. Idempotent and needs no sudo; backs up what it changes; `--status`, `--addons-only`, `--from-step N`, `--dry-run`. Not a skill: a script plus README. | bash · curl · python3 (all on SteamOS) · optional `gum` (fetched) |
| [`wow-install`](./wow-install) | `/wow-install`: companion to `steam-deck-wow/setup.sh`. First checks whether setup has started and which of its 8 steps are done (via the read-only `--status` flag, over SSH or from what the user reads off the Deck), then what went wrong in the last run, then gives the exact fix and the short resume command. Includes `space-check.sh` (`curl -sL is.gd/deckspace \| bash`): free space on the Deck and each microSD card vs. what WoW needs; and `bnet-folder.sh` (`curl -sL is.gd/deckbnet \| bash`): sets Battle.net's default install folder to the microSD card. | none · optional SSH to the Deck |
| [`switch-login`](./switch-login) | Run two Claude Code accounts on one machine (`claude` for the default account; `claude2` or an optional `claude-<name>` for the second, with shared settings, skills and transcripts) and move a live session to the other account with `/switch-login`: it opens the conversation there with Remote Control on and keeps the old session open until you confirm the new one works. | bash or zsh · optional `tmux` + the `new` skill |

Dependencies are the review lenses the skill leverages — **recommended, not required**. The skill is skill-agnostic and falls back to role-prompted general agents when a lens isn't installed; it also recommends installing a stronger lens set when the agent is thin. (`superpowers:writing-skills` was used to author it.)

## Guidance

Advice and pre-prompts that are not skills live in [`guidance/`](./guidance). Each `guidance/<name>.md` is linked to `~/.agents/<name>.md` on every sync. Claude loads it through an `@` import in `~/.claude/CLAUDE.md` and Codex through a `~/.codex/AGENTS.md` symlink.

| Guidance | Description |
|----------|-------------|
| [`coding-principles`](./guidance/coding-principles.md) | Readability, naming, scope, reuse and review habits for any coding task, from the user's PR feedback. |

## External skills

Skills from third-party plugins and marketplaces are not stored here. They are listed in [`external-skills.json`](./external-skills.json) (Claude Code marketplaces and plugins, plus Codex skill sources pinned to a commit). After a `git pull` on any machine, run:

```bash
./sync-external.sh --dry-run   # preview
./sync-external.sh             # apply
```

It needs `jq`, and uses the `claude` and `codex` CLIs when present. It is idempotent: it only adds missing marketplaces and plugins, never overwrites an existing Codex skill that differs from the pinned copy, and never runs code from the cloned repos. Claude plugin versions in the manifest are recorded, not enforced (`claude plugin install` cannot pin). Internal marketplaces sit under the `private` key, which the script ignores.

### Shared skills

The `shared` section lists pinned skill sources (`repo`, `ref`, `subpath`, optional `dest`, default `~/.agents/skills`, which Codex and OpenCode scan). Each skill is copied there and linked into `~/.claude/skills`. A differing existing skill is kept and reported. Pins change only by editing the manifest.

```bash
./sync-external.sh --shared-only   # shared section only; combine with --dry-run to preview
```

`skill-sync/scripts/sync.sh` runs this on every sync and prints changes and failures. Tests: `skill-sync/tests/sync-test.sh`.
