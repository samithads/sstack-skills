# sstack-skills

sstack-skills is based on tstack-skills by Tashila-109; see [Credits](#credits).

Agent skills that make your coding agent work like a small, careful engineering team.

You describe a task and how you will know it is done.
A **lead** agent picks the right playbook, such as a bug fix, a feature or a refactor, and runs it in its own Git worktree.
It hands scoped jobs to **worker** agents, checks their work, and asks you before anything merges.
Every step leaves an evidence file that the next step reads, and a script refuses to call the task done while one is missing.
So the rigor is checked, not assumed.

```text
/sstack users see "Hello, undefined" when they pass a name. Repro first, then fix it.
Done means `node greet.mjs Ada` prints "Hello, Ada".
```

The lead reproduces the bug, traces the cause, has a worker write a failing test and the fix, gets it reviewed, and comes back with the proof and one question: merge it?

## What you get

- **Playbooks for each kind of work.**
  Bug fix, feature, refactoring, investigation, performance, prototype, opening and babysitting a PR, multi-phase plans, and more.
  The lead picks one at intake and tells you which.
- **Skills behind the steps.**
  Exploring code (`how`, `why`), design bakeoffs (`architect`, `arena`), adversarial review (`interrogate`, `two-axis-review`), test-first fixes (`tdd`), and 24 engineering principles you can steer by name.
- **Evidence you can read.**
  Each task keeps its brief, the repro, the mechanism, the red and green test runs, each reviewer's findings, and a final report in `.sstack/tasks/<id>/`.
- **You stay in charge.**
  Nothing merges, deploys or gets deleted without your word.

## Where it runs

sstack works in any agent harness that loads skills.
An orchestrator adds automation on top.

| Runtime | Workers run as | Tasks start | Best for |
| --- | --- | --- | --- |
| **Any harness**: Claude Code, Codex, Cursor, OpenCode, Pi and others | Your harness's own subagents, on your lead's model | You open a session per task; the lead makes the worktree and tells you where | Trying sstack, or working in the tool you already use |
| **[T3 Code](https://t3.codes)** | T3 child tasks, on the model each role names, waking the lead when done | You open a thread in **New worktree** mode | Running several tasks at once with a sidebar of threads |
| **[Herdr](https://herdr.dev)** | Agent panes beside the lead, on the model each role names | You start a pane; the lead opens a tab per task | Terminal-first work across Claude Code, Codex and Pi |
| **Orca** | Orca workers in the lead's workspace, on the model each role names, waking the lead when done | You open a workspace per task, or the lead opens one | Mixing Claude and Codex in one task, such as a final review from another model family |

[What changes without an orchestrator](docs/runtimes/any-harness.md#what-you-keep-and-what-you-lose) lists the trade-offs.

## Quick start

You need Node.js 20 or newer, Git, and at least one agent harness you are signed in to.
Install the GitHub CLI `gh` if you want tasks delivered as pull requests.

**1. Install the skills globally**, choosing the harnesses you use:

```sh
npx skills add samithads/sstack-skills -g -a claude-code codex cursor opencode pi -y
```

Leave out `-a ... -y` to pick harnesses from a list.
[Install](#install) has the plugin marketplaces and Claude Desktop.

**2. Set up a project.**
Start your agent in a Git repository with at least one commit, and run the setup skill once:

| Harness | Setup | Start a task |
| --- | --- | --- |
| Claude Code, Cursor | `/sstack-setup` | `/sstack` |
| Codex, or any T3 thread | `$sstack-setup` | `$sstack` |
| Pi | `/skill:sstack-setup` | `/skill:sstack` |
| Anything else | `Read ~/.agents/skills/sstack-setup/SKILL.md and follow it.` | `Read ~/.agents/skills/sstack/SKILL.md and follow it.`, then your request |

**3. Start a task** with your goal and how you will know it is done.
The lead tells you which playbook it chose and where to continue.

[Getting started](docs/getting-started.md) walks through a first task end to end in about 15 minutes.

## Install

The skills come in four plugins, in a marketplace named `sstack`:

| Plugin | Holds |
| --- | --- |
| `sstack-eng` | The sstack workflow and every engineering skill |
| `sstack-pm` | Product management skills; empty for now |
| `sstack-work` | Everyday work skills; empty for now |
| `sstack-marketing` | Marketing skills; empty for now |

Pick one way to install per harness, because two installs list every skill twice.
`sstack-setup` recognizes only the `npx skills` install for now, and stops when it finds a plugin alone.
To run `/sstack` tasks, use `npx skills`; the plugins suit using the other skills on their own.

### T3 Code, Orca and any other harness

```sh
npx skills add samithads/sstack-skills -g -a claude-code codex cursor opencode pi -y
```

### Claude Code

```text
/plugin marketplace add samithads/sstack-skills
/plugin install sstack-eng@sstack
```

Plugin skills carry the plugin's name, such as `/sstack-eng:how`.

### Cursor

On a team plan, open **Dashboard → Plugins**, choose **Add Marketplace** under Team Marketplaces, and import `https://github.com/samithads/sstack-skills` from its repository.
Then install `sstack-eng` from that marketplace in Cursor.
Without a team marketplace, use `npx skills`.

### Codex

```sh
codex plugin marketplace add samithads/sstack-skills
codex plugin add sstack-eng@sstack
```

### Claude Desktop

Build the zips from a clone of this repository:

```sh
node scripts/pack-desktop.mjs
```

In Claude Desktop, open the **Plugins** page, choose **Add → Upload plugin**, and pick `dist/sstack-eng.zip`.
**Add → Add marketplace** with `samithads/sstack-skills` works from the repository instead, without a zip.

## Documentation

- [Getting started](docs/getting-started.md): install, fix a bug in a practice project, and read what the lead left behind.
- The guide:
  [start a task](docs/guide/01-route-work.md),
  [understand the code](docs/guide/02-understand.md),
  [design](docs/guide/03-design.md),
  [build and clean up](docs/guide/04-build-and-clean.md),
  [verify and ship](docs/guide/05-verify-and-ship.md),
  [run while away](docs/guide/06-run-while-away.md),
  [steer by principle](docs/guide/07-principles.md),
  [plan across phases](docs/guide/08-plan-across-phases.md), and
  [recipes and pitfalls](docs/guide/09-recipes-and-pitfalls.md).
- Runtimes: [any harness](docs/runtimes/any-harness.md), [T3 Code](docs/runtimes/t3.md), [Herdr](docs/runtimes/herdr.md) and [Orca](docs/runtimes/orca.md).
- [Concepts](docs/concepts.md): why the workflow is built this way.
- [Reference](docs/reference.md): files, commands, the models file and every skill.

Not sure which skill or playbook fits? Ask `/sstack-help`, `$sstack-help` in Codex, or `/skill:sstack-help` in Pi.

## Contributing

[AGENTS.md](AGENTS.md) has the repository's layout, rules and checks.
Run the script tests with `node --test plugins/*/skills/*/scripts/*.test.mjs`.
Report security problems privately, as [SECURITY.md](SECURITY.md) says.

## Credits

sstack-skills builds on the work below.
License texts and third-party notices are in [LICENSE.md](LICENSE.md), kept exactly as upstream.

### tstack-skills by Tashila-109

- Source: https://github.com/Tashila-109/tstack-skills
- License: MIT (Copyright (c) 2026 Tashila Fernando)
- Imported commit: `5033e903570d0bfd56526beee7932febed8d42c3`
- Imported on: 2026-12-23
- What: the whole tree, unchanged, as the baseline of this repo.

### pstack by poteto (upstream of tstack-skills)

- Source: https://github.com/cursor/plugins/tree/main/pstack
- License: MIT (Copyright (c) 2026 Lauren Tan), per `pstack/LICENSE` and `"license": "MIT"` in `pstack/plugin.json`.
  The cursor/plugins repo has no root license file; the license sits in the pstack folder.
- Imported commit: none recorded, because its text came in through tstack-skills at the commit above.
- What: most playbooks and the `principle-*` skills in tstack-skills adapt this skill set.
  Its notice is in LICENSE.md under "Lauren Tan".

### Cursor

- Source: upstream review skills by Cursor; LICENSE.md records no URL.
- License: MIT (Copyright (c) 2026 Cursor)
- Imported commit: none recorded, because the text came in through tstack-skills.
- What: thermo-nuclear-review, thermo-nuclear-code-quality-review and thermo-review adapt these skills.
  Its notice is in LICENSE.md under "Cursor".

### skills by Matt Pocock

- Source: https://github.com/mattpocock/skills
- License: MIT (Copyright (c) 2026 Matt Pocock)
- Adapted commit: `c55ee46073ed923f86ce59a5eb3b6d895095d1b7`, through tstack-skills.
- What: grilling, grill-with-docs, domain-modeling, codebase-design, writing-for-agents, teach, handoff, two-axis-review, to-spec and to-tickets adapt these skills.
  Its notice is in LICENSE.md under "Matt Pocock".

### tstack by Theo Browne

- Source: Theo Browne's tstack repository, a different project from tstack-skills; LICENSE.md records no URL.
- License: MIT (Copyright (c) 2026 Theo Browne)
- Imported commit: none recorded, because the text came in through tstack-skills.
- What: the modernize and takeover playbooks, the full send and full stop overrides, the test permission in the proof reference, the attribution on babysit's replies, and the required-check and retry logic in `sstack.mjs pr-state` adapt skills from it.
  Its notice is in LICENSE.md under "Theo Browne".

### pm-skills by phuryn (planned, not yet imported)

- Source: https://github.com/phuryn/pm-skills
- License: MIT
- Imported commit: none yet.
- Status: planned, not yet imported.
  Nothing from it is in this repo yet.

### marketingskills by Corey Haines (planned, not yet imported)

- Source: https://github.com/coreyhaines31/marketingskills
- License: MIT (Copyright (c) 2025 Corey Haines)
- Imported commit: none yet.
- Status: planned, not yet imported.
  Nothing from it is in this repo yet.

## License

MIT, in [LICENSE.md](LICENSE.md), which also holds the notices for the third-party MIT text these skills adapt.
