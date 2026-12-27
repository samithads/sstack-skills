#!/usr/bin/env bash
# Worktree prune audit. Classifies every git worktree by size, merge
# state, uncommitted work, remote/PR state, and the most recent chat that
# operated in it. Emits a table sorted by size with a suggested bucket. Never
# deletes anything; its one write is a fetch of the base ref. Deletion stays a
# human-gated step in the playbook.
#
# Where Orca is installed, it also asks Orca what is open in each worktree. A
# check that could not run gives cannot-check in place of safe, and the WHY
# column says which one.
#
# Usage: worktree-audit.sh [-b|--base <ref>] [repo-path]
#   repo-path defaults to the current repo.
#   -b sets the ref the MERGED column checks against (e.g. origin/integration).
#   Without it the base is origin/HEAD, then origin/main, then origin/master.
#   origin/HEAD is the remote's default branch, not necessarily the branch PRs
#   merge into; pass -b when they differ.
set -u

base=""
while [ $# -gt 0 ]; do
	case "$1" in
	-b|--base) [ $# -ge 2 ] || { echo "error: $1 needs a ref" >&2; exit 2; }; base="$2"; shift 2 ;;
	-h|--help) sed -n '2,/^set -u/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
	-*) echo "error: unknown option: $1" >&2; exit 2 ;;
	*) break ;;
	esac
done

repo="${1:-$(git rev-parse --show-toplevel 2>/dev/null)}"
[ -z "$repo" ] && { echo "not in a git repo; pass a repo path" >&2; exit 1; }
cd "$repo" || exit 1
git rev-parse --git-dir >/dev/null 2>&1 || { echo "error: not a git repo: $repo" >&2; exit 1; }

# Main worktree is the first entry; everything else is a candidate.
main_wt=$(git worktree list --porcelain | sed -n 's/^worktree //p' | head -1)

if [ -z "$base" ]; then
	for cand in "$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)" origin/main origin/master; do
		[ -n "$cand" ] && git rev-parse --verify --quiet "$cand^{commit}" >/dev/null && { base="$cand"; break; }
	done
	[ -z "$base" ] && { echo "error: no base ref (origin/HEAD, origin/main, origin/master all missing); pass -b <ref>" >&2; exit 1; }
	echo "warn: no -b given; MERGED checks against $base" >&2
fi

# The base drives the merge check. The fetch is best-effort (stale is fine for
# a first pass) and runs before the check, since -b may name a branch not
# fetched yet. The explicit refspec creates it even in a single-branch clone.
case "$base" in
origin/*) git fetch origin "+refs/heads/${base#origin/}:refs/remotes/$base" --quiet 2>/dev/null \
	|| echo "warn: could not fetch $base; merged column may be stale" >&2 ;;
esac
git rev-parse --verify --quiet "$base^{commit}" >/dev/null 2>&1 || { echo "error: base ref not found: $base" >&2; exit 1; }

# Prints "!<reason>" and succeeds when folder $1 is there but cannot be listed.
unreadable() {
	local err
	[ ! -e "$1" ] && [ -x "${1%/*}" ] && return 1
	err=$(LC_ALL=C ls -A "$1/" 2>&1 >/dev/null) && return 1
	case "$err" in *"No such file"*) return 1 ;; esac
	echo "!cannot read $1"
}

# PR state by branch, fetched once. A failure matters only where GitHub could hold PRs.
prs=$(mktemp)
pr_gap=""
if ! command -v gh >/dev/null 2>&1; then
	git remote -v | grep -qi github && pr_gap="!no gh command, so PRs were not checked"
elif ! err=$(gh pr list --author "@me" --state all --limit 1000 --json number,state,headRefName \
	--jq '.[] | "\(.headRefName)\t#\(.number)/\(.state)"' 2>&1 >"$prs"); then
	pr_gap="!gh could not list PRs: $(printf '%s\n' "$err" | head -1)"
	git remote -v | grep -qi github || case "$err" in *"known GitHub host"*|*"no git remotes"*|*"gh auth login"*) pr_gap="" ;; esac
fi

# Orca's data folders. It keeps a Claude home per profile there, and Codex homes.
# The Orca screen reader also uses ~/.local/share/orca, so that one counts only with an agent home in it.
orca_dirs=$(
	for d in "${ORCA_USER_DATA_PATH:-}" "${APPDATA:+$APPDATA/orca}" "$HOME/Library/Application Support/orca" "${XDG_CONFIG_HOME:-$HOME/.config}/orca"; do
		[ -n "$d" ] && [ -e "$d" ] && printf '%s\n' "$d"
	done
	d="$HOME/.local/share/orca"
	for h in claude-profiles codex-runtime-home codex-accounts; do [ -e "$d/$h" ] && { printf '%s\n' "$d"; break; }; done
)
# Every folder that can hold sessions: subfolder $1 of the homes on stdin, once each, since Orca links profiles to one folder.
session_dirs() {
	while IFS= read -r d; do
		[ -n "$d" ] && { (cd "$d/$1" 2>/dev/null && pwd -P) || printf '%s\n' "$d/$1"; }
	done | sort -u
}
claude_dirs=$({
	printf '%s\n' "$HOME/.claude" "${CLAUDE_CONFIG_DIR:-}"
	printf '%s\n' "$orca_dirs" | while IFS= read -r o; do
		[ -n "$o" ] && for p in "$o"/claude-profiles/*/; do printf '%s\n' "${p}home"; done
	done
} | session_dirs projects)
codex_dirs=$({
	printf '%s\n' "$HOME/.codex" "${CODEX_HOME:-}"
	printf '%s\n' "$orca_dirs" | while IFS= read -r o; do
		[ -n "$o" ] && for p in "$o"/codex-runtime-home/ "$o"/codex-accounts/*/; do printf '%s\n' "${p}home"; done
	done
} | session_dirs sessions)

# What Orca has open, as "<worktree>\t<use>\t<last activity>" lines, or one "!<reason>" line.
# Orca opens chats in worktrees it did not make, so with Orca installed no worktree is ruled out without its answer.
orca_ps() {
	command -v node >/dev/null 2>&1 || { echo "!no node command, so Orca was not asked"; return; }
	git worktree list --porcelain | sed -n 's/^worktree //p' | node -e '
		const env = process.env;
		const cli = env.ORCA_CLI_COMMAND || (process.platform === "linux" ? "orca-ide" : "orca");
		const norm = (p) => (process.platform === "win32" ? p.replace(/\\/g, "/").toLowerCase() : p);
		const fail = (why) => { require("fs").writeSync(1, "!Orca did not answer (" + String(why).split("\n")[0] + "): open Orca and run this again\n"); process.exit(); };
		const worktrees = require("fs").readFileSync(0, "utf8").split(/\r?\n/).filter(Boolean);
		// The answer to one Orca command that only reads, or undefined when Orca does not know the worktree it names.
		const ask = (...args) => {
			let out;
			try {
				out = require("child_process").execFileSync(cli, [...args, "--environment", "local", "--json"],
					{ encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], timeout: 30000, maxBuffer: 1 << 28, windowsHide: true });
			} catch (err) {
				if (err.code === "ENOENT") fail("no " + cli + " command");
				if (err.code === "ETIMEDOUT") fail("no reply in 30 seconds");
				let error = {};
				try { error = JSON.parse(err.stdout).error; } catch {}
				if (error.code === "selector_not_found") return undefined;
				fail(error.message || err.message);
			}
			const { result } = JSON.parse(out);
			if (result.truncated) fail("its list was cut short");
			return result;
		};
		try {
			const rows = ask("worktree", "ps", "--limit", "100000").worktrees;
			const { agents } = ask("agent", "list");
			const { terminals } = ask("terminal", "list", "--limit", "100000");
			for (const w of worktrees) {
				const inside = (path) => norm(path) === norm(w) || norm(path).startsWith(norm(w) + "/");
				const inRow = (r) => inside(r.worktreeId.replace(/^.*?::/, ""));
				const mine = rows.filter((r) => inside(r.path));
				// Its worktree lists leave out a worktree it did not make, with a chat open there too, but show and the other lists do not.
				if (!mine.length) mine.push(...[ask("worktree", "show", "--worktree", "path:" + w)].filter(Boolean).map((r) => r.worktree));
				const uses = new Set();
				let last = 0;
				for (const a of [...agents.filter(inRow), ...mine.flatMap((r) => r.agents || [])]) uses.add((a.agent || a.agentType || "agent") + " " + (a.state || "open"));
				if (terminals.some(inRow) || mine.some((r) => r.liveTerminalCount || r.hasAttachedPty || r.unverifiableTerminalCount)) uses.add("terminal");
				if (mine.some((r) => r.isPinned)) uses.add("pinned");
				// Orca stamps a worktree it makes, which is no use of it.
				for (const r of mine) if (r.lastActivityAt > (r.createdAt || 0)) last = Math.max(last, Math.floor(r.lastActivityAt / 1000));
				console.log([w, [...uses].join(", "), last].join("\t"));
			}
		} catch (err) {
			fail("an answer has an unknown form, " + err.message);
		}
	' || echo "!Orca was not asked, because node failed"
}
orca_rows=""
if [ -n "$orca_dirs${ORCA_CLI_COMMAND:-}${ORCA_AGENT_SESSION_ID:-}${ORCA_TERMINAL_HANDLE:-}" ] || git worktree list | grep -q '/orca/workspaces/'; then
	orca_rows=$(orca_ps)
	orca_rows=${orca_rows:-"!Orca was not asked, because node printed nothing"}
fi

# The last 30 days of Codex sessions, read once: "<time>\t<cwd as JSON>" lines, and a "!<reason>" line for what could not be read.
codex_rows=$(printf '%s\n' "$codex_dirs" | while IFS= read -r d; do
	unreadable "$d" && continue
	[ -d "$d" ] || continue
	scan_err=$(mktemp)
	{
		find "$d/" -name '*.jsonl' -mtime -30 -exec stat -c '%Y %n' {} + 2>/dev/null || find "$d/" -name '*.jsonl' -mtime -30 -exec stat -f '%m %N' {} +
		find "$d/" -name '*.jsonl' -mtime -30 -exec grep -Ho '"cwd":"[^"]*"' {} +
	} 2>"$scan_err" | awk '
		{ i = index($0, ":\"cwd\":\"") }
		!i { t[substr($0, index($0, " ") + 1)] = $1; next }
		!seen[$0]++ { print t[substr($0, 1, i - 1)] "\t" substr($0, i + 8, length($0) - i - 8) }'
	[ -s "$scan_err" ] && echo "!cannot read all of $d"
	rm -f "$scan_err"
	[ -n "$(find "$d/" -name '*.jsonl.zst' -mtime -5 2>/dev/null | head -1)" ] && echo "!cannot read recent compressed sessions in $d"
done)

# Gaps that touch every worktree, besides those in orca_rows and codex_rows.
gaps=$(
	[ -n "$pr_gap" ] && printf '%s\n' "$pr_gap"
	printf '%s\n' "$orca_dirs" | while IFS= read -r o; do
		[ -n "$o" ] && for d in "$o" "$o/claude-profiles" "$o/codex-accounts"; do unreadable "$d"; done
	done
	printf '%s\n' "$claude_dirs" | while IFS= read -r d; do unreadable "$d"; done
)

# The time of the newest Claude Code and Pi session in a worktree, per folder, or
# a "!<reason>" line for a folder it could not read. Both keep one folder per checkout.
# ponytail: Grok sessions are not scanned; add them if a Grok chat is ever the only one.
chat_times() {
	local pi="${1#/}"
	{
		printf '%s\n' "$claude_dirs" | while IFS= read -r d; do [ -d "$d" ] && printf '%s\n' "$d/${1//[^A-Za-z0-9]/-}"; done
		printf '%s\n' "$HOME/.pi/agent/sessions/--${pi//[\/:]/-}--"
	} | while IFS= read -r d; do
		unreadable "$d" && continue
		[ -d "$d" ] || continue
		f=$(ls -t "$d"/*.jsonl 2>/dev/null | head -1)
		[ -n "$f" ] && { stat -c %Y "$f" 2>/dev/null || stat -f %m "$f"; }
	done
}
now=$(date +%s)

echo "# base: $base"
printf "SIZE\tAGE\tMERGED\tDIRTY\tREMOTE\tPR\tLAST_CHAT\tBUCKET\tWHY\tWORKTREE\n"

git worktree list --porcelain | sed -n 's/^worktree //p' | while IFS= read -r wt; do
	[ "$wt" = "$main_wt" ] && continue

	size=$(du -sh "$wt" 2>/dev/null | awk '{print $1}')
	head=$(git -C "$wt" rev-parse HEAD 2>/dev/null)
	head_ts=$(git -C "$wt" log -1 --format='%ct' HEAD 2>/dev/null || echo 0)
	age=$([ "$head_ts" -gt 0 ] 2>/dev/null && echo "$(( (now - head_ts) / 86400 ))d" || echo "?")

	# Squash-merged branches are not ancestors of the base, so PR state is the
	# real signal; merge-base only catches fast-forward/rebase merges.
	git merge-base --is-ancestor "$head" "$base" 2>/dev/null && merged=YES || merged=no

	# Distinguish real WIP (tracked edits) from disposable untracked scratch.
	status_gap=""
	porcelain=$(git -C "$wt" status --porcelain 2>/dev/null) || status_gap="!git status failed there"
	if [ -n "$status_gap" ]; then dirty="?"
	elif [ -z "$porcelain" ]; then dirty=clean
	elif printf '%s\n' "$porcelain" | grep -qv '^??'; then
		dirty="wip:$(printf '%s\n' "$porcelain" | grep -cv '^??')"
	else dirty="scratch:$(printf '%s\n' "$porcelain" | grep -c '^??')"; fi

	branch=$(git -C "$wt" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "")
	if [ -z "$branch" ]; then remote=detached
	elif git -C "$wt" show-ref --verify --quiet "refs/remotes/origin/$branch"; then
		[ "$(git -C "$wt" rev-parse "origin/$branch" 2>/dev/null)" = "$head" ] \
			&& remote=pushed \
			|| remote="ahead$(git -C "$wt" rev-list --count "origin/$branch..HEAD" 2>/dev/null)"
	else remote=no-remote; fi

	pr=$([ -n "$branch" ] && branch="$branch" awk -F'\t' '$1 == ENVIRON["branch"] { print $2; exit }' "$prs")
	[ -z "$pr" ] && pr="-"

	# Git for Windows prints C:/a/b, where Codex records C:\\a\\b, and case does not matter.
	cwd="$wt" fold=""
	case "$wt" in [A-Za-z]:/*) cwd=$(printf '%s' "$wt" | sed 's#/#\\\\#g'); fold=1 ;; esac
	{ IFS= read -r last_ts; IFS= read -r orca_use; IFS= read -r gap; } <<<"$(
		{
			printf '%s\n' "$orca_rows" "$codex_rows" "$gaps" "$status_gap"
			chat_times "$wt"
		} | wt="$wt" cwd="$cwd" fold="$fold" awk -F'\t' '
			function at(time) { if (time + 0 > last + 0) last = time }
			/^!/ { if (!seen[$0]++) gap = gap (gap == "" ? "" : "; ") substr($0, 2); next }
			NF == 3 && $1 == ENVIRON["wt"] { use = $2; at($3) }
			NF == 2 && ($2 == ENVIRON["cwd"] || (ENVIRON["fold"] && tolower($2) == tolower(ENVIRON["cwd"]))) { at($1) }
			NF == 1 { at($1) }
			END { print last + 0 ? last : 0; print use; print gap }'
	)"
	last=$([ "$last_ts" -gt 0 ] && { date -r "$last_ts" '+%Y-%m-%d' 2>/dev/null || date -d "@$last_ts" '+%Y-%m-%d'; } || echo "-")
	recent=$([ "$last_ts" -gt 0 ] 2>/dev/null && [ $(( (now - last_ts) / 86400 )) -le 4 ] && echo yes || echo no)

	case "$dirty" in wip:*) bucket=hold-wip ;; *)
		case "$pr" in *OPEN*) bucket=hold-open-pr ;; *)
			if [ -n "$orca_use" ]; then bucket=hold-orca
			elif [ "$recent" = yes ]; then bucket=verify-recent-chat
			elif [ "$merged" = YES ] || case "$pr" in *MERGED*) true ;; *) false ;; esac; then
				[ -z "$gap" ] && bucket=safe || bucket=cannot-check
			else bucket=review; fi ;;
		esac ;;
	esac

	why="${orca_use:+in Orca: $orca_use}${orca_use:+${gap:+; }}$gap"
	printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n" \
		"$size" "$age" "$merged" "$dirty" "$remote" "$pr" "$last" "$bucket" "${why:--}" "$wt"
done | sort -t$'\t' -k1,1 -rh

rm -f "$prs"
