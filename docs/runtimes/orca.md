# sstack on Orca

This guide shows how sstack maps onto Orca, and how to check on running work.
[runtime-orca.md](../../plugins/sstack-eng/skills/sstack/references/runtime-orca.md) owns the exact commands the agents run.

## What runs where

| Role | In Orca | Checkout |
| --- | --- | --- |
| Lead | The agent you start in the task's workspace, best as a chat | The workspace, which is its own Git worktree |
| Worker | An Orca worker titled `<task id> <name>`, on the agent, model and effort its role names | The lead's workspace |
| Coordinator | None: the autopilot programs do not run on Orca yet | |

A worker that must build or run competing code, such as an arena candidate, gets its own workspace, which the lead removes once it has taken what it needs.

## How sstack knows it runs in Orca

Orca sets `ORCA_AGENT_SESSION_ID` in a chat and `ORCA_TERMINAL_HANDLE` in a terminal.
When either is set, the agent runs `orca orchestration run-current --json`, which only reads, and uses the Orca runtime when Orca answers for that session.
T3 Code and Herdr are checked first, because a session started from an Orca terminal inherits Orca's variables.
When a variable is set but Orca does not answer, the lead says so and runs the task on the [standalone runtime](any-harness.md), where every worker uses the lead's own model.

## Set up models

Run the setup skill in Orca once, `/sstack-setup` in Claude Code or `$sstack-setup` in Codex.
It asks for a budget, shows every role with its model, and writes only models it confirmed to `~/.sstack/models.md`.
Orca lists some models your account cannot run, so setup makes one short call to each model you choose.

If you ran setup outside T3 Code, Herdr and Orca before, that file holds only `inherit`, which runs every worker and every review on your lead's own model.
Setup on Orca offers to replace those lines.
Accept, or the final review stays on the same model as the coding.

For a final review from another model family, the `review` line needs seats from two families, such as:

```text
review: claude/claude-opus-5-5@high, codex/gpt-6.1-sol@high
```

A Claude lead then gets the Codex seat for that review, and a Codex lead gets the Claude seat.

Orca has no fast-mode flag for workers, so sstack refuses a `+fast` seat there.

## Start a task

Open a new workspace for the task, start Claude or Codex in it, and invoke sstack with your goal and how you will know it is done:

| Agent | Command |
| --- | --- |
| Claude Code | `/sstack` |
| Codex | `$sstack` |
| Pi | `/skill:sstack` |

Start the lead as a chat, not in a terminal.
A terminal agent can stop on a question of its own, such as Claude Code's offer to change your default permission mode, and until you answer it no worker's report reaches the lead.

Your list of workspaces is your task list, one per task.

If you start a ship task in the project's main checkout, the lead creates a workspace named after the task ID, on branch `task/<task id>`, and starts a new lead there as a chat, on the `lead` seat in your models file.
It tells you to continue in that workspace, and stops.
A read-only question can run in any checkout.

## Check on a lead

Open the lead's chat and ask it where the task stands.
Workers show as their own chats or terminals in the same workspace, and Orca closes each one about two minutes after it reports.
A worker that waits on an approval shows it in its own chat, and only you answer it.
Whether workers open as chats or terminals follows your Orca setting for that agent.
A Codex terminal can stop at startup to ask about its hooks.
Answer that yourself, because sstack never does.

## Stop running work

Stop the lead's turn, then tell it what to change.
The lead stops its workers and makes no commits, pushes or new workers until you tell it to go on.

## After the merge

The workspace stays, because removing it ends the lead's chat.
Remove it in Orca, or, when the lead made it, tell the lead to.
Orca refuses to remove a workspace with uncommitted changes, and keeps a branch it cannot prove is merged.
For follow-ups, the lead lists them in its final reply and adds them to `.sstack/backlog.md`, each with an ID, or files them in the tracker the project names.
To take one, open a new workspace and name its ID, or its tracker issue, in your request.
