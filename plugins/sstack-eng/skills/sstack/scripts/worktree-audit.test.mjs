import assert from "node:assert/strict";
import { execFile, execFileSync } from "node:child_process";
import { chmodSync, copyFileSync, existsSync, linkSync, mkdirSync, mkdtempSync, readdirSync, realpathSync, rmSync, symlinkSync, utimesSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, dirname, join, resolve } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

const AUDIT = join(dirname(fileURLToPath(import.meta.url)), "worktree-audit.sh");
const WINDOWS = process.platform === "win32";
const ORCA = process.platform === "linux" ? "orca-ide" : "orca";
// Each audit starts about a hundred programs, which takes Windows some ten seconds, so the tests share the time.
const SLOW = { timeout: 180_000 };
const DAY = 86_400_000;
const NODE = execFileSync("node", ["-p", "process.execPath"], { encoding: "utf8" }).trim();
// On Windows a plain "bash" can be WSL's, so take the one Git ships.
const BASH = WINDOWS ? resolve(execFileSync("git", ["--exec-path"], { encoding: "utf8" }).trim(), "../../../bin/bash.exe") : "bash";
const made = [];
after(() => made.forEach((dir) => rmSync(dir, { recursive: true, force: true })));

// A repo with two merged worktrees, "used" and "unused", in a home of its own, with stand-ins for gh and Orca.
function scratch() {
	const dir = realpathSync(mkdtempSync(join(tmpdir(), "sstack-audit-")));
	made.push(dir);
	const [repo, home, bin, tools] = ["my repo", "home", "bin", "tools"].map((name) => join(dir, name));
	for (const path of [home, bin, tools]) mkdirSync(path);
	const git = (...args) => execFileSync("git", args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] });
	git("init", "-q", "-b", "main", repo);
	git("-C", repo, "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c", "commit.gpgsign=false", "commit", "-q", "--allow-empty", "-m", "init");
	git("init", "-q", "--bare", join(dir, "origin.git"));
	git("-C", repo, "remote", "add", "origin", join(dir, "origin.git"));
	git("-C", repo, "push", "-q", "origin", "main");
	for (const name of ["used", "unused"]) git("-C", repo, "worktree", "add", "-q", "-b", name, join(dir, "my_wt", name));
	// As Git prints them, which on Windows is with forward slashes.
	const paths = git("-C", repo, "worktree", "list", "--porcelain").split(/\r?\n/).filter((line) => line.startsWith("worktree ")).map((line) => line.slice(9));
	const [used, unused] = ["/used", "/unused"].map((end) => paths.find((path) => path.endsWith(end)));

	if (WINDOWS) {
		// Windows starts only a real program without a shell, so there each stand-in is Node, told to answer and exit before anything else.
		writeFileSync(join(bin, "fake.cjs"), `const fs = require("fs"), path = require("path");
const name = path.join(__dirname, path.basename(process.execPath, ".exe"));
if (fs.existsSync(name + ".out")) { fs.writeSync(1, fs.readFileSync(name + ".out")); process.exit(Number(fs.readFileSync(name + ".code", "utf8"))); }\n`);
	} else {
		// Only what the script needs, so a test can leave a tool out.
		for (const tool of ["awk", "bash", "date", "du", "find", "git", "grep", "head", "ls", "mktemp", "rm", "sed", "sort", "stat", "tr"])
			symlinkSync(execFileSync("sh", ["-c", `command -v ${tool}`], { encoding: "utf8" }).trim(), join(tools, tool));
	}
	const stand = (name, out, code = 0) => {
		writeFileSync(join(bin, `${name}.out`), out);
		writeFileSync(join(bin, `${name}.code`), String(code));
		const program = join(bin, WINDOWS ? `${name}.exe` : name);
		if (existsSync(program)) return;
		if (!WINDOWS) return writeFileSync(program, `#!/bin/sh\ncat "$0.out"\nexit "$(cat "$0.code")"\n`, { mode: 0o755 });
		try {
			linkSync(NODE, program);
		} catch {
			copyFileSync(NODE, program);
		}
	};
	// One answer that serves every Orca command: rows from ps, the worktree show finds, and the paths with an open agent or terminal.
	const orca = (rows, { agents = [], terminals = [], ...extra } = {}) => {
		const id = (path) => ({ worktreeId: `repo::${path}` });
		const lists = {
			worktrees: rows.map((row) => ({ agents: [], ...row })),
			agents: agents.map((path) => ({ agent: "codex", state: "working", ...id(path) })),
			terminals: terminals.map(id),
			worktree: { isPinned: false, lastActivityAt: 0 },
		};
		stand(ORCA, JSON.stringify({ ok: true, result: { truncated: false, ...lists, ...extra } }));
	};
	const data = join(home, ".config", "orca");
	const log = (folder, text, daysAgo = 0) => {
		mkdirSync(folder, { recursive: true });
		const file = join(folder, "session.jsonl");
		writeFileSync(file, `${text}\n`);
		const time = new Date(Date.now() - daysAgo * DAY);
		utimesSync(file, time, time);
	};
	const audit = async ({ node = true, env = {} } = {}) => {
		const base = Object.fromEntries(Object.entries(process.env).filter(([key]) => !/^(ORCA_.*|CLAUDE_CONFIG_DIR|CODEX_HOME|APPDATA|XDG_CONFIG_HOME|HOME|PATH|GH_.*)$/i.test(key)));
		const path = [bin, ...(node ? [dirname(NODE)] : []), ...(WINDOWS ? [] : [tools])];
		// cat is the POSIX stand-ins' own.
		if (!WINDOWS && !existsSync(join(tools, "cat"))) symlinkSync("/bin/cat", join(tools, "cat"));
		const { stdout } = await promisify(execFile)(BASH, [AUDIT.replaceAll("\\", "/"), "-b", "origin/main", repo.replaceAll("\\", "/")], {
			env: { ...base, HOME: home, PATH: path.join(delimiter), ...(WINDOWS ? { NODE_OPTIONS: `--require "${join(bin, "fake.cjs").replaceAll("\\", "/")}"` } : {}), ...env },
			encoding: "utf8",
		});
		const [, header, ...rows] = stdout.trim().split(/\r?\n/).map((line) => line.split("\t"));
		const byPath = new Map(rows.map((row) => [row.at(-1), Object.fromEntries(header.map((name, i) => [name, row[i]]))]));
		assert.deepEqual([...byPath.keys()].sort(), [used, unused].sort());
		return { used: byPath.get(used), unused: byPath.get(unused) };
	};
	return { dir, repo, home, bin, data, git, used, unused, stand, orca, log, audit };
}
const claudeName = (path) => path.replace(/[^A-Za-z0-9]/g, "-");
const jsonPath = (path) => JSON.stringify(WINDOWS ? path.replaceAll("/", "\\") : path);

describe("worktree-audit", { concurrency: 3 }, () => {
	test("audit finds a Claude session in any Orca profile, and leaves an unused worktree safe", SLOW, async () => {
		const { data, used, log, orca, audit } = scratch();
		orca([]);
		const folder = join(data, "claude-profiles", "other", "home", "projects", claudeName(used));
		log(folder, "{}");
		let rows = await audit();
		assert.equal(rows.used.BUCKET, "verify-recent-chat");
		assert.deepEqual([rows.unused.BUCKET, rows.unused.WHY], ["safe", "-"]);
		log(folder, "{}", 10);
		rows = await audit();
		assert.equal(rows.used.BUCKET, "safe", "a chat from ten days ago that Orca no longer has open");
	});

	test("audit reads CLAUDE_CONFIG_DIR, and the Codex homes Orca keeps", SLOW, async () => {
		const { dir, data, used, unused, log, orca, audit } = scratch();
		orca([]);
		log(join(dir, "claude", "projects", claudeName(used)), "{}");
		log(join(data, "codex-runtime-home", "home", "sessions", "2026"), `{"type":"session_meta","payload":{"cwd":${jsonPath(unused)}}}`);
		const rows = await audit({ env: { CLAUDE_CONFIG_DIR: join(dir, "claude") } });
		assert.equal(rows.used.BUCKET, "verify-recent-chat");
		assert.equal(rows.unused.BUCKET, "verify-recent-chat");
	});

	test("audit holds a worktree Orca has a chat, a terminal or a pin in", SLOW, async () => {
		const { data, used, unused, orca, audit } = scratch();
		mkdirSync(data, { recursive: true });
		const now = Date.now();
		// Orca prints some Windows paths with backslashes, and case does not matter there.
		const asOrca = WINDOWS ? used.replaceAll("/", "\\").toUpperCase() : used;
		orca([{ path: asOrca, agents: [{ agentType: "claude", state: "done" }] }, { path: unused, createdAt: now, lastActivityAt: now }]);
		let rows = await audit();
		assert.deepEqual([rows.used.BUCKET, rows.used.WHY], ["hold-orca", "in Orca: claude done"]);
		assert.equal(rows.unused.BUCKET, "safe", "Orca's stamp for a worktree it has just seen is no use of it");
		orca([{ path: `${used}/sub`, liveTerminalCount: 1, isPinned: true }, { path: unused, createdAt: now - DAY, lastActivityAt: now }]);
		rows = await audit();
		assert.deepEqual([rows.used.BUCKET, rows.used.WHY], ["hold-orca", "in Orca: terminal, pinned"]);
		assert.equal(rows.unused.BUCKET, "verify-recent-chat");
		// Orca's worktree lists leave out a worktree it did not make.
		orca([], { agents: [used], terminals: [unused] });
		rows = await audit();
		assert.deepEqual([rows.used.BUCKET, rows.used.WHY], ["hold-orca", "in Orca: codex working"]);
		assert.deepEqual([rows.unused.BUCKET, rows.unused.WHY], ["hold-orca", "in Orca: terminal"]);
		orca([], { worktree: { isPinned: false, lastActivityAt: now } });
		rows = await audit();
		assert.equal(rows.unused.BUCKET, "verify-recent-chat", "a chat Orca closed today in a worktree its lists leave out");
	});

	test("audit marks nothing safe when Orca is installed and cannot answer", SLOW, async () => {
		const { data, bin, stand, orca, audit } = scratch();
		const why = async (options) => {
			const { used, unused } = await audit(options);
			assert.deepEqual([used.BUCKET, unused.BUCKET], ["cannot-check", "cannot-check"]);
			return unused.WHY;
		};
		mkdirSync(data, { recursive: true });
		assert.match(await why(), /Orca did not answer \(no orca(-ide)? command\)/);
		stand(ORCA, JSON.stringify({ ok: false, error: { message: "Orca is not running" } }), 1);
		assert.match(await why(), /Orca did not answer \(Orca is not running\): open Orca and run this again/);
		orca([], { truncated: true });
		assert.match(await why(), /its list was cut short/);
		orca([], { worktrees: undefined });
		assert.match(await why(), /unknown form/);
		assert.match(await why({ node: false }), /no node command/);
		rmSync(data, { recursive: true });
		const { unused } = await audit({ node: false });
		assert.equal(unused.BUCKET, "safe", "a machine without Orca needs neither Orca nor Node");
		assert.ok(existsSync(bin));
	});

	test("audit marks nothing safe when a session folder cannot be read", SLOW, async (t) => {
		const { data, home, used, orca, audit } = scratch();
		orca([]);
		const profile = join(data, "claude-profiles", "p", "home");
		mkdirSync(profile, { recursive: true });
		writeFileSync(join(profile, "projects"), "not a folder");
		let rows = await audit();
		assert.equal(rows.unused.BUCKET, "cannot-check");
		assert.match(rows.unused.WHY, /^cannot read .*claude-profiles\/p\/home\/projects$/);
		rmSync(join(profile, "projects"));

		const sessions = join(home, ".codex", "sessions");
		mkdirSync(sessions, { recursive: true });
		writeFileSync(join(sessions, "rollout.jsonl.zst"), "x");
		rows = await audit();
		assert.equal(rows.unused.BUCKET, "cannot-check");
		assert.match(rows.unused.WHY, /recent compressed sessions/);
		rmSync(sessions, { recursive: true });

		const folder = join(home, ".claude", "projects", claudeName(used));
		mkdirSync(folder, { recursive: true });
		if (WINDOWS) execFileSync("icacls", [folder, "/deny", "*S-1-1-0:(RD)"], { stdio: "ignore" });
		else chmodSync(folder, 0);
		try {
			readdirSync(folder);
			return t.diagnostic("this user can read every folder, so the denied folder was not tested");
		} catch {
			rows = await audit();
		} finally {
			if (WINDOWS) execFileSync("icacls", [folder, "/remove:d", "*S-1-1-0"], { stdio: "ignore" });
			else chmodSync(folder, 0o755);
		}
		assert.equal(rows.used.BUCKET, "cannot-check");
		assert.equal(rows.unused.BUCKET, "safe", "only the worktree whose folder is closed is in doubt");
	});

	test("audit reads PRs without jq, and says when it could not", SLOW, async () => {
		const { repo, git, used, stand, audit } = scratch();
		stand("gh", "used\t#7/OPEN\n");
		let rows = await audit();
		assert.deepEqual([rows.used.PR, rows.used.BUCKET, rows.unused.PR, rows.unused.BUCKET], ["#7/OPEN", "hold-open-pr", "-", "safe"]);
		git("-C", repo, "remote", "add", "hub", "https://github.com/example/example.git");
		stand("gh", "", 1);
		rows = await audit();
		assert.equal(rows.unused.BUCKET, "cannot-check");
		assert.match(rows.unused.WHY, /^gh could not list PRs/);
		for (const file of ["gh", "gh.exe", "gh.out"]) rmSync(join(dirname(repo), "bin", file), { force: true });
		rows = await audit();
		assert.match(rows.unused.WHY, /^no gh command/);
		git("-C", repo, "remote", "remove", "hub");
		writeFileSync(join(git("-C", used, "rev-parse", "--absolute-git-dir").trim(), "index"), "broken");
		rows = await audit();
		assert.deepEqual([rows.used.DIRTY, rows.used.BUCKET, rows.used.WHY], ["?", "cannot-check", "git status failed there"]);
		assert.equal(rows.unused.BUCKET, "safe");
	});
});
