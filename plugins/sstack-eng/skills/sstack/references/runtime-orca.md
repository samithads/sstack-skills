# Orca runtime

Use this when an Orca chat or an Orca terminal runs you, as the router's [Start](../SKILL.md#start) checks.
[dispatch.md](dispatch.md) owns the verbs, seats and depth.
This file owns the calls.
On 2026-12-26, on Orca 1.4.322 for Windows with Claude Code 2.1.357 and Codex 0.179.0, these ran live on a trial project:
- the detection in a Claude chat, a Codex chat and a Claude terminal, and setup replacing an `inherit`-only models file;
- a bug fix from intake to merge: launch-lead into a new workspace, three Claude workers, a final review by a Codex worker on `gpt-6.1-sol`, and the lead removing its own workspace;
- workers' reports waking a lead in a chat, a candidate in its own worktree, stopping a worker, notify and its reply, and a chat in place of a worker stuck on Codex's hook review.

The same day, with the same versions and an unedited `sstack.mjs` installed per project, a second bug fix ran on Windows from intake to merge.
There a lead in the primary checkout ran launch-lead as written, with `--surface chat`, and the new lead merged on the human's word and removed its own workspace.
Not yet run live: watch-pr, a handoff of a lead's own task, a Codex lead, a lead in a terminal woken by a report, a panel started in parallel, a worker's question, and macOS or Linux.

`sstack.mjs` means `node <sstack skill directory>/scripts/sstack.mjs`.
`orca` means the program `ORCA_CLI_COMMAND` names, or `orca` on your PATH when that variable is empty.
Never print the value of an `ORCA_*` variable, because some hold tokens.
Orca's own guides are `orca skills get orchestration` and `orca skills get orca-cli`.
Where they and this file differ on an sstack task, follow this file.

## Facts to rely on

- Each worker is an Orca worker: a chat or a terminal, as the human's Orca settings choose, on the agent, model and effort its seat names.
  Orca also decides its permission mode from those settings, and sstack passes no permission flag.
- `orca orchestration worker-start` returns once the worker has its brief, and the worker's `worker_done` wakes you.
  So end your turn after you start workers, and never poll, sleep, or run `check --wait`.
- In a chat, a worker's message arrives whole as your next message.
  In a terminal, the wake names a `check` command: run it once to read the message.
- An agent in a terminal can stop on a dialog, such as Codex's hook review at startup, or Claude Code's offer to change the default permission mode after a turn.
  A worker's report cannot wake a lead whose terminal shows one, and the report waits in `orca orchestration check`.
  Never answer such a dialog, because the answer can change the human's settings.
  Tell the human where it is.
- A worker is known by its Dispatch ID, `ctx_...`, in the start receipt.
  `orca orchestration worker-list --json` lists your workers with their Dispatch IDs and titles, so a compacted thread can find them again.
- Orca closes a finished worker about two minutes after its report, unless the receipt says `keptOpen`, and `worker-read` still reads it after that.
- Seats come from `sstack.mjs seat "<role>" --runtime orca --task <id>` as `{ "args": [...] }`, which already holds the agent, the model and the effort.
  A `+fast` seat is refused, because `worker-start` has no fast-mode flag.
  So is a harness whose model Orca cannot choose, because it would run on another model without saying so.
- For an `inherit` seat, pass `--agent <your harness> --model <your own model ID>`, and `--effort <your effort>` when you know it.
  Without `--model`, Orca starts that agent on its own default model, which may not be yours.
- When every seat in the models file is `inherit`, as setup on the standalone runtime writes it, every worker and every review runs on your own model.
  Tell the human so once, before you delegate, and offer to run **sstack-setup** again.
- Put any text with more than one line in a file, and pass it with `--spec-file` or `--body-file`, because shells differ in how they quote it.
- When a start or a send fails, do only what Orca prints.
  Never start the same worker again to be safe: look for it with `worker-list` first.
- Touch only what this task started.
  Never close, stop, message or remove a workspace, terminal, chat or worker you did not start, and never run `orca orchestration reset` or `orca workspace cleanup run`.

## Lead

### Your chat

The human opens a workspace in Orca for each task and talks to you in its chat or terminal.
A new workspace is its own Git worktree, on a branch Orca named, so intake's checkout check passes.
That workspace belongs to the human.
Never remove it yourself.

### launch-lead

A lead uses this to move a ship task out of the primary checkout, and to hand off its task to a fresh lead.

1. Run `sstack.mjs seat "lead <playbook>" --runtime orca --task <id>`.
2. From the primary checkout, which must be on the default branch with no uncommitted changes, run `orca worktree create --name <id> --branch task/<id> --base-branch <default branch> --no-parent --json`.
   Keep `.result.worktree.id` and `.result.worktree.path`.
   When `.result.worktree.branch` is not `refs/heads/task/<id>`, that branch name was taken: stop and tell the human.
   If the primary checkout has a `skills-lock.json`, the skills are installed per project, so run `sstack.mjs link-skills <worktree path>` too.
   For a handoff, skip this step: the workspace exists, and `orca worktree current --json` prints its ID.
3. Write the launch block from dispatch.md to `<home>/tasks/<id>/launch.md`, with `runtime: orca` and no `coordinator:` line.
4. Run `orca agent launch --worktree 'id:<worktree id>' <args...> --surface chat --prompt 'sstack launch: read <absolute path of launch.md> in full. It is your launch block.' --json`.
   A terminal agent can stop on a dialog of its own, and then no worker's report wakes it, so ask for a chat.
   When Orca refuses a chat for that agent, run the command again without `--surface chat`.
   For `inherit`, pass your own agent, model and effort, as [Facts to rely on](#facts-to-rely-on) says.
5. Write the new lead's address and the worktree ID to `<home>/tasks/<id>/lead.txt`.
   The address is `orca_session_id:<.result.outcome.sessionId>` for a chat, or `.result.outcome.handle` for a terminal.
6. Tell the human to continue in the workspace named `<id>`, and stop.

### report and hold

A coordinator never runs here, so report and hold do not apply.

### notify (another task's lead)

Run `orca orchestration send --to <address> --type question --subject 'from <your task id> lead' --body-file <file> --json` with the address in that task's `lead.txt`.
Its body starts with `from <your task id> lead:`.
It waits for the other lead's turn to end, then wakes it, and its reply wakes you.
A new message of type `status` wakes nobody, so never send one.
A lead in a workspace the human opened has no `lead.txt`, so ask the human which chat it is.
Answer another lead's message with `orca orchestration reply --id <message id> --body-file <file>`.

### delegate

1. Run `sstack.mjs seat "<role>" --runtime orca --task <id>`.
   A panel prints one line per seat.
2. Write each worker's brief, per dispatch.md.
3. Write the filled worker preamble to `<home>/tasks/<id>/launch/<name>.md`, with this line after its block:

   ```text
   Orca: once your result file is written, send worker_done as Orca's preamble says, with your verdict line as its --subject and the result path as its --report-path. Use --outcome succeeded for DONE, and --outcome failed for BLOCKED or FAILED.
   ```

4. From your worktree, run `orca orchestration worker-start --environment local --worktree current <args...> --task-title '<id> <name>' --spec-file <that file> --json`.
   Keep the Dispatch ID it returns.
   Each start waits for its agent, often about ten seconds, so start independent workers together from one shell command, up to four at a time.
5. When a receipt's `state` is not `ready`, run the `next` command it prints.
   A `waitingOnHuman` there means the worker's terminal stopped on a dialog, so start that worker as [a chat](#a-worker-stuck-on-a-startup-dialog) instead.
6. When every independent worker is started, end your turn.

### A worker stuck on a startup dialog

A chat shows no such dialog, but Orca can neither stop nor close a chat attached this way, so use it only for a worker that got stuck.

1. Stop the stuck worker, as [collect](#collect) says.
2. Run `orca agent launch --worktree 'path:<your worktree>' <args...> --surface chat --json` with the same seat and no `--prompt`, and keep `.result.outcome.handle` and `.result.outcome.sessionId`.
3. Run `orca orchestration worker-start --environment local --terminal <handle> --task-title '<id> <name>' --spec-file <the same file> --json`, with no seat flags.
   Its report wakes you like any other.
4. Name the chat's seat and session ID in the evidence that cites its result, because this receipt does not show the model.
5. To stop it, run `orca orchestration send --to dispatch:<dispatch id> --interrupt --subject 'stop' --body 'Stop now, and start nothing more.' --json`.
   Its turn has ended once `orca agent show orca_session_id:<session id> --json` shows `mainAgentState` as `done`.
   A command it started can outlive the turn.
6. Tell the human that this chat stays open until its workspace is removed or they close it, and that choosing Chat for that agent in Orca's settings avoids this.

### collect

Each `worker_done` wakes you with the worker's verdict line.
Read its result file.
When a wake is an `escalation`, the worker stopped without reporting.
Run `orca orchestration worker-show --dispatch <dispatch id> --json` and `orca orchestration worker-read --dispatch <dispatch id> --json` before you decide anything, because a worker reported `lost` may still run.
When you wait on several workers, collect the one that woke you and end your turn again.
A question from a worker arrives as a message too.
Answer it with `orca orchestration reply --id <message id> --body-file <file>`.
When `worker-show` has a `waitingOnHuman` on a worker that was already running, it waits on an answer only the human may give, so tell them which worker it is.
A fix round is a new worker with consolidated scope, never a message to the finished one.
To stop a running worker, run `orca orchestration worker-stop --dispatch <dispatch id> --json`.
It has ended once that prints `"state":"stopped"`.
On `stop_unknown`, keep its locks and tell the human.

### A candidate that needs its own checkout

Arena and swarm candidates that must build or run code need their own worktree, and Orca makes one for each:

1. Commit what the candidates start from, when anything is uncommitted.
2. Record `git status --porcelain` in your own worktree.
3. Delegate each candidate as [delegate](#delegate) says, with `--worktree new-child --name <id>-<name> --base-branch <your task branch>` in place of `--worktree current`.
   Its brief's SCOPE says it works in its own new worktree, and its SKILLS name each `SKILL.md` by absolute path.
4. The receipt's `workspace` is the new worktree's ID, and the part after `::` is its path.
   Orca may add a prefix to the branch name, so read it with `git -C <path> branch --show-current`.
   After you collect the candidate, take what you need from that path, and confirm `git status --porcelain` in your own worktree is unchanged.
5. A candidate leaves its work uncommitted, and Orca refuses to remove a worktree that has any.
   So commit it on the candidate's own branch first, with `git -C <path> add -A` and `git -C <path> commit -m "chore: keep candidate <name>"`.
   Then run `orca orchestration worker-release --dispatch <dispatch id> --json`, then `orca worktree rm --worktree 'id:<worktree id>' --json`.
   That removes the worktree and keeps the branch.
   Never add `--force`: a refusal means stop and look.

Design sketches that only write files need no worktree: give each candidate its own directory under `<home>/tasks/<id>/evidence/`.

### Opening a PR

Give the human the PR's full URL.

### watch-pr

Orca's own `watch-pr` automation serves its bots only, so read the PR yourself.
Run `sstack.mjs pr-state <pr number> --wait <seconds>`, at most 540.
Run it in the background when your harness wakes you as a background command exits, and in the foreground otherwise, with `--wait` at least a minute below your shell tool's timeout.
On `WAITING review-required` or `WAITING approval`, tell the human the PR waits on their review or approval, and end your turn, because polling cannot clear a gate that waits on a person.
On any other `WAITING`, run it again; a review bot can take half an hour.
On any other verdict, read new review comments with `gh pr view <url> --comments` and act per the babysit playbook.
Never poll with a sleep loop of your own.

### Heartbeat

There is none.
Orca's automations have not been shown to wake a running lead.
Your wakes are a worker's report, another lead's message, and the human.
On each wake, run `sstack.mjs status <id>` and collect each finished worker it lists and you have not read.
Before you end a turn with work left and no worker running, tell the human what is left and what message continues it.

### After the merge

Removing a workspace ends every agent in it, you included, so it is never part of the merge itself.

1. Confirm with `orca orchestration worker-list --json` that none of this task's workers is still running.
2. Tell the human the task is done and the workspace can go: they can remove it in Orca, or tell you to.
3. For a workspace that launch-lead made, on the human's word, give your final message first.
   Then run `orca worktree rm --worktree 'id:<worktree id>' --delete-branch --json` as your last action.
   It refuses when the worktree has uncommitted changes, and it keeps a branch whose merge Orca cannot prove, such as one that landed by squash.
   For `pr`, once `gh pr view <pr> --json state` shows `MERGED`, the human may delete that branch with `git branch -D`.
   A refusal means stop and look, never force.

## Coordinator

The autopilot programs are not supported on Orca yet.
Orca can start leads and carry messages between them, but holding a lead at once, and waking a coordinator on a schedule, have not been shown to work.
When intake picks `autopilot-full` or `autopilot-stack` here, tell the human those programs run on T3 Code or Herdr, and stop.
Offer instead to run the queue's items one at a time, each as an ordinary task the human starts in its own workspace with that item's request.

## Proving on the real surface

Drive a web UI, a CLI or a simulator with the project's `verify-*` skill.
Without one, `orca skills get orca-cli --reference browser` covers Orca's own browser, which can drive a web page.
Save screenshots and recordings into the task's `evidence/` folder, or the path your brief names, and cite that copy.

## History

`orca agent list --json` lists the open chats and terminals with their Orca session IDs, and `orca agent read <orca_session_id:id> --json` prints what one said.
`orca orchestration worker-read --dispatch <dispatch id> --json` reads a worker, a closed one too.
For older sessions, `orca search "<phrase>" --path <checkout> --json` searches them when the human turned that on, which `orca search --index-status --json` shows.
Otherwise read your harness's own session files for this checkout, as [the Herdr reference's History](runtime-herdr.md#history) lists them.
On Windows, and when Orca manages the account, a harness can keep them elsewhere, such as under `CLAUDE_CONFIG_DIR`.

## Worktrees in use

A worktree is in use while an agent or a terminal is open in it.
`worktree-audit.sh` asks Orca for both, and for pins and last activity, and reads the session logs of every Claude profile and Codex home Orca keeps.
It never marks such a worktree `safe`, nor any worktree while Orca is installed and does not answer.
On 2026-12-27, on Orca 1.4.322 for Windows, it ran live on a scratch repo: it held a worktree with an idle Claude chat open, and marked an unused one `safe`.
`orca worktree ps` and `orca worktree list` left that worktree out, because Orca had not made it, so never read a missing row there as unused.
To check one worktree yourself, `orca agent list --worktree 'path:<worktree>' --json` and `orca terminal list --worktree 'path:<worktree>' --json` show both.
When either cannot answer, treat the worktree as in use and ask the human.

## Worker

Never start a worker, a lead or a workspace, and never message anyone but your lead.
Orca's preamble says how to report: send `worker_done` once, after your result file is written.
