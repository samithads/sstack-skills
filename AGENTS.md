# Working on sstack-skills

This repository is the sstack workflow as agent skills: a router, playbooks, engineering skills, principles, and scripts with nothing to install by hand.
Read [README.md](README.md) to install and use it, and [docs/concepts.md](docs/concepts.md) for why it is built this way.

## Layout

```text
skills/sstack/              the router: roles, rules, intake table, principles index
  playbooks/                one file per kind of work
  references/               dispatch rules, the coordinator, the T3, Herdr and standalone runtimes, the worker preamble
  scripts/                  sstack.mjs (home, brief, check, backlog, status, seat, check-seats, preflight, lock, unlock, pr-state, exclude, link-skills) and check-plan.mjs, with tests beside them
skills/sstack-setup/        project setup and the models file template
skills/chart/               the chart skill, its themes, and chart.mjs (check, render, stale), which fetches its renderer into ~/.sstack/cache on first use
skills/<name>/              every other skill; agents/openai.yaml, on each skill marked disable-model-invocation, keeps Codex from invoking it on its own
docs/                       getting started, the guide, runtime guides, concepts and reference
CREDITS.md                  the upstream sources, the same text as the README's Credits section
LICENSE.md                  the MIT license and the third-party notices
SECURITY.md                 what to report and how
```

## Rules

- Name the upstream sources this skill set came from only in the Credits section of `README.md`, in `CREDITS.md` and in the third-party notices of `LICENSE.md`.
  Never name them anywhere else: not in skills, docs, file names, branches or commit messages.
  Say "upstream" when you must refer to them there.
  Their licenses require the notices in `LICENSE.md`, so keep those as they are.
  A skill adapted from a new source gets its notice there, and an entry with its source, author, license, URL and commit in both the README's Credits section and `CREDITS.md`, which hold the same text.
- Scripts own facts and agents own judgment.
  A rule that can be checked exactly belongs in `sstack.mjs`, not in more skill text.
- One owner per rule.
  State it once, in the file that owns it, and link to it from everywhere else.
- Skills that came from upstream keep their wording, so a later upstream change ports with a small diff.
  Change a vendored sentence only to remove a name, retarget a Cursor-only rule, or add an `Artifact:` line or an "In an sstack task" note.
  The playbooks the router marks Adapted or Coordinator's program, `create-verification-skill` and `maintain-verification-skill` are sstack rewrites, so port upstream changes into them by hand.
  New text follows the `unslop` and `technical-writing` skills, one sentence per line.
- Simplest thing that works.
  No abstraction with one implementation and no config for a value that never changes.

## Checks

- `node --test skills/*/scripts/*.test.mjs` must pass, and so must `bun test ./skills/`.
- After editing a skill, install it from this checkout to try it: `npx skills add "$PWD" -g -a <your agents> -y`.
  This replaces your global copies, so drop `-g` and run it inside a test project to keep them.
- A claim that something works on a runtime names the date and version it was measured on, in that runtime's reference, not only in a commit message.

## Git

- Commit messages follow Conventional Commits, such as `feat(sstack): ...`.
- Never force-push, and never delete a branch or worktree whose work has not landed.
