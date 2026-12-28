---
name: handoff
description: Write a handoff so that another agent, login, machine or cloud session can go on with this conversation without its history. Use for /handoff, "write a handoff", before a context or usage limit, when a chat moves where its transcript can't follow (a cloud chat to another login, another machine, another harness), or when switch-login asks for one. For an Aiur Executor use aiur-handoff.
---

# Handoff

The reader has none of this conversation. What isn't in the document is lost. Write what they need to act, not what happened.

1. **Collect, don't remember.** Check before you write: `git status` and unpushed commits in every checkout you touched, open pull
   requests and their checks, running jobs, agents and monitors, the goal, open questions to the user. Push or commit what only exists here.
2. **Write it** to `~/.local/state/convos/handoffs/<chat name>-<UTC time>.md` (never overwrite an older one). In a cloud session, answer with the
   whole document instead. Sections, in this order; leave out empty ones:
   - **State in three lines:** what this is, whether the goal is still active, the very next action.
   - **Goal and the user's standing rules**, word for word where they gave them. Say who decided what.
   - **In progress:** per item the repo, branch, commit, PR, what is done, what is proven and how, the next step.
   - **Waiting:** on the user (the exact question), on others, on a time.
   - **To restart:** monitors, listeners, schedules, services, each with its command.
   - **Where things are:** paths, links, ids, scripts, accounts by name.
   - **Traps:** what went wrong and what to do instead, including your own mistakes.
   - **Not done, not checked.**
3. **Separate** done from proven, facts from guesses, the user's words from yours. Exact ids and commands; dates with time zone.
4. **No secrets:** say where a key is, never the key. If it may reach a public place, take out names, private projects and hosts.
5. **Read it once as the reader.** Could they do the next action from this page alone? Then hand it over: its path, or its text.

The receiving side: read it all, check the "in progress" items against the real state, and only then act. It is a report, not an
order: standing rules and permissions of the new session still apply.
