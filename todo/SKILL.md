---
name: todo
description: Use whenever something waits on the user, on any machine or project: a command only they can run (sudo, interactive login, another machine), a purchase, a download, a login, a decision, something to review or read. Also for "/todo", "/remind", "remind me to X", "add that to my list". Adds the item to the user's to-do app (the its-everdred/todo repo, todos.json), tagged by type and project. Never put these in chat-start reminders or ~/remind.md.
---

# Todo

The user's to-do list is one JSON file, `todos.json`, in the `its-everdred/todo` repo. Its web page renders the list, sortable and filterable by type and project. It is the only place for things that wait on the user: chats no longer surface reminders on start, so anything not in the list is lost.

The page is hosted at https://everdred-todo.netlify.app and reads the list from Netlify Blobs (store `todo`, key `todos`) behind the key in `~/.config/ogm/todo-key`; never print or commit that key. `todo.py add` and `done` push the file to the site automatically (a failed push only warns; git stays the backup). `todo.py push` / `pull` sync by hand.

## Adding

1. Get the repo: `git -C ~/github/todo pull -q` (first time: `gh repo clone its-everdred/todo ~/github/todo`).
2. Add one item per thing the user must do, in order if they depend on each other:
   ```
   ~/github/todo/scripts/todo.py add --title "<what, in plain words>" --type <decide|run|login|buy|download|review|read> \
     --project <OGM|aiur|Khala|NUC|PC|personal|…> [--command "<pasteable command>"] [--why "<why, a few words>"] \
     [--link <url>] [--due YYYY-MM-DD] --source "<host> <claude|codex> <session id>"
   ```
   - The title says what to do, not how. Reuse an existing project name (`todo.py list --all`) before inventing one.
   - `--command` must paste as is (include the `cd`, use `~` paths). `--due` means "not before"; compute dates with `date -d tomorrow +%F` (macOS: `date -v+1d +%F`).
   - `--source` lets a later agent find the chat: the session id is in `~/github/skills/todo/scripts/ctx.sh` output; `scripts/log.sh <transcript>` prints that chat.
   - Never put keys, serials, keyed download links or tokens in an item (the script refuses obvious ones). Say where to find them instead.
3. Commit and push: `git -C ~/github/todo commit -qam "todo: <title>" && git -C ~/github/todo push -q`.
4. Tell the user in one line what you added.

## Ticking

`todo.py done <id>` only when the user says it's done or a cheap, side-effect-free check proves it (`ls`, `gh issue view`). Then commit and push. Don't run the user's commands yourself unless they ask.
