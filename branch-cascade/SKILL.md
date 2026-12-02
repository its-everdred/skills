---
name: branch-cascade
description: Use when upstream branch changes need propagating through stacked PRs, dependent branches need syncing, or the user asks to watch, rebase, merge or cascade a branch stack.
---

# Branch Cascade

Synchronize dependent branches. Updating a branch is not approval to merge its PR.

**Run the cascade in the background, never in the foreground conversation.** Use the listener below or a background agent, so the conversation stays free. The foreground does only the PR the user is focused on, if they ask for it by name.

**Run `scripts/cascade.mjs` for every one-off cascade and every pre-merge check, and `scripts/autorebase.sh` (below) to keep a stack current. Do not hand-run `git rebase`, `git merge` or `git push` on a stack.** The scripts hold the rules below, so they do not depend on this text being remembered. Run it from any worktree of the repo, `node <skill-dir>/scripts/cascade.mjs`. Its tests are `node --test scripts/cascade.test.mjs`.

## Standing strategy

Rebase, never merge. This is the owner's standing rule, so do not ask. A merge cascade puts every parent's old commits into each child's history. GitHub's rebase after a squash merge then replays them and conflicts, and the PR can pass 100 commits and trip the agent-approval gate. The only exception is a child that has an approval on its head, where `--merge` keeps it (a force-push would dismiss it: "The merge-base changed after approval"). The script refuses `--merge` for any other child. An approved PR is never force-pushed unless the user says so.

An approved PR with auto-merge set and passing checks is left alone: GitHub merges it, and a push would restart CI. Update an approved PR only when it is actually blocked (conflict, or a required "up to date" rule; `strict_required_status_checks_policy: false` means behind is not blocking).

## Commands

| Need | Command |
|---|---|
| Child branches follow an updated parent | `cascade.mjs rebase <bottom> <child>... [--parent-old SHA] [--verify CMD]` (dry run) then the same with `--push` |
| Check before a parent merges | `cascade.mjs preflight <bottom> <child>...` |

Branches are names or PR numbers, bottom first. Always dry-run first and show the output.

- **`--parent-old`:** pass the bottom's previous tip when the bottom was rewritten, because the merge-base default would then replay its old commits. Find it in the PR's force-push event or the reflog. If it cannot be found, stop and ask.
- **`--verify` and `--workdir`:** pass the repo's typecheck, for example `--verify "cd apps/api && pnpm exec tsc --noEmit"`. It needs `node_modules`, so also pass `--workdir <clean worktree with deps>`, which the script refuses if dirty. A failure stops the chain.
- **`--push`:** publishes each branch with an explicit lease. It stops if a branch moved on origin since the snapshot, and it never skips a branch silently.
- **What `rebase` checks:** the child contains the old parent tip, no merge commits, fewer than 100 commits against the base, and the new tree is unchanged for a branch with an approval. It stops on any conflict and reports the files.
- **What `preflight` checks:** merge commits, the commit count, that each child contains its parent's current tip, and a dry run of squashing the bottom onto the base and rebasing each child onto it. Do not tell the user a merge is safe until `preflight` passes.

## Rules the script cannot enforce

1. Read repository instructions and confirm live PR heads, bases and states with `gh` before running.
2. Use clean isolated worktrees. Leave dirty worktrees untouched. Never stash, reset or delete someone else's work.
3. Resolve a conflict only when intent is clear, keeping validation, authorization and error handling. Otherwise stop and report.
4. Report each branch's old and new SHA, the check results and anything skipped. If a chain fails midway, report the pre-update and current SHA of each branch.
5. A lease rejection means another writer moved the branch. Stop, fetch, report the new tip and wait. Never retry with a broader force.
6. Never rebase or force-push protected or default branches.

## Approvals and merging

- Any push dismisses an approval unless the tree is unchanged. A rebase that keeps the tree keeps the approval. Do not claim otherwise without checking. The `approval-guard` hook blocks pushes that would dismiss one and passes the identical retry once after the user approves in chat.
- For an approved stack, recommend `gh stack merge <pr>`. It merges every PR up to the chosen one in one operation, so the children are never retargeted or pushed. All PRs in it must be open, non-draft, approved and green. Do not merge a bottom PR alone when its children are approved.
- Merged alone, the next PR is retargeted and GitHub rebases it. If that conflicts, run `cascade.mjs rebase` for the remaining PRs and say that any push may dismiss approvals.

## Automatic listener (default)

Use `scripts/autorebase.sh` for keeping a stack current. **Default `auto`: each PR is rebased and force-pushed with a lease until it is approved, then it gets a merge commit and a fast-forward push.** A force-push changes the merge-base and dismisses approvals on every PR above it; merge-commit updates left them intact. `--merge` treats every PR that way and `--rebase` rebases every PR. **No agent is needed unless it reports a conflict.**

```bash
git worktree add --detach <dir>   # clean checkout the script may reset freely
bash <skill-dir>/scripts/autorebase.sh --repo OWNER/NAME --worktree <dir> PR1 PR2 PR3   # bottom first
```

Run it under the host's monitor (Monitor in Claude Code, max 30 minutes, re-arm on expiry). Add `--dry-run` first to see the planned heads, and `--once` to update a single time and exit.

- **Acts when** the bottom open PR is behind the default branch and has no approval, so upstream changes propagate through the stack on their own, or GitHub reports it `BEHIND` (required up-to-date rule) or `DIRTY` (conflict), or a child is not on top of its parent. Once the bottom PR is approved, mere lag is ignored, because a push restarts CI and can put the approval at risk, and it acts only when blocked. `--eager` follows every move even when approved; `--only-blocked` acts only when blocked. It then updates the whole open stack in order and publishes it in one `git push --atomic`, so the stack never shows as diverged between pushes. An unapproved PR is rebased onto the new parent. An approved PR gets a merge commit whose tree is what a rebase would produce, with the old head and the new parent as parents, so the push is a fast-forward and the PR's diff stays its own changes.
- **Boundaries** come from the parent's current head, the reflog (`merge-base --fork-point`) and heads the script replaced earlier. After a parent merges, the next PR is rebased onto the default branch from the parent's final head.
- **Events** are single lines: `UPDATED`, `MERGED`, `DONE`, `CONFLICT`, `STOP`. An `UPDATED` line gives each PR's kind (`rebase` or `merge`) and lists PRs that were approved before the push, so check they stayed approved.
- **Exit 2 / `CONFLICT`:** nothing was pushed. Only now start a background agent to resolve it, with the strategy and snapshots from the event. **Exit 1 / `STOP`:** a human decision (closed PR, lease rejection, boundary not found).
- It runs no tests. Use it only when CI is the gate; otherwise verify before pushing as in the sections above.
- It never merges, comments, retargets, approves, or touches a branch outside the listed PRs.

## Always-on daemon (preferred for a long stack)

Use this when the user asks for the cascade to run. Keep the plist in `~/.config/branch-cascade/`, not `~/Library/LaunchAgents/`, so it never starts at login; `launchctl bootstrap` starts it on demand and `bootout` stops it. `scripts/cascade-daemon.sh` runs `autorebase.sh` until stopped, restarts it after a stop, pushes over HTTPS with the `gh` login (no ssh agent needed), and sends one macOS notification per distinct conflict or stop. List a PR number or, for a branch with no PR yet, its branch name, bottom first:

```bash
git worktree add --detach <dir>   # dedicated, never used by hand
# ~/.config/branch-cascade/local.branch-cascade.<name>.plist runs:
#   bash <skill-dir>/scripts/cascade-daemon.sh --repo OWNER/NAME --worktree <dir> PR_OR_BRANCH...
launchctl bootstrap gui/$(id -u) ~/.config/branch-cascade/local.branch-cascade.<name>.plist
```

Logs go to `<dir>.cascade.log` and `~/Library/Logs/branch-cascade/`. Stop it with `launchctl bootout gui/$(id -u)/local.branch-cascade.<name>`. It exits by itself when every listed PR has merged. Add a newly opened PR by adding its number to the plist and re-bootstrapping. A conflict is the only case that needs an agent or a human; the daemon leaves the branches untouched and notifies.

## If an approval gets dismissed

Comment `@OptimismBot please reapprove` on the PR to get it re-approved. The user posts it, or says so; the script and the agent never comment on their own. Use it after a force-push that could not be avoided, or when an approval shows as dismissed for "The merge-base changed after approval". Prefer avoiding the dismissal first: merge commits for approved PRs, never a force-push.

## Watch and report

Start a background listener only when requested, and not on PRs with auto-merge set: `scripts/autorebase.sh`, or the host's background/monitor facilities for anything else. Record the stack, snapshots and lock ownership, and recheck PR states and remote changes each iteration. A closed or merged PR or a changed base pauses that chain for reassessment, not automatic retargeting, and a merged parent makes the recorded old boundary stale. Stop and release owned locks on cancellation. Report updated branches and SHAs, checks, blockers and listener status, and unresolved operations without discarding them.

**Never approve, merge, close or retarget PRs, delete branches, or enable auto-merge without separate explicit authorization.**
