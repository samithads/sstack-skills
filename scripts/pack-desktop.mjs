#!/usr/bin/env node
// Builds dist/<plugin>.zip for each plugin in the marketplace, for upload to Claude Desktop.
// Packs the committed HEAD, so commit first. Each zip holds .claude-plugin/, skills/ and LICENSE.md.
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, rmSync } from "node:fs";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("..", import.meta.url));
const git = (...args) => execFileSync("git", args, { cwd: root, encoding: "utf8" }).trim();
const { plugins } = JSON.parse(readFileSync(new URL("../.claude-plugin/marketplace.json", import.meta.url), "utf8"));

if (git("status", "--porcelain", "--", "plugins", "LICENSE.md")) console.warn("warning: uncommitted changes under plugins/ or LICENSE.md may be missing from the zips");

rmSync(new URL("../dist", import.meta.url), { recursive: true, force: true });
mkdirSync(new URL("../dist", import.meta.url));
for (const { name, source } of plugins) {
	const zip = `dist/${name}.zip`;
	// The archived subtree has no .gitattributes, so turn off CRLF conversion here.
	git("-c", "core.autocrlf=false", "-c", "core.eol=lf", "archive", "--format=zip", `--output=${zip}`, "--add-file=LICENSE.md", `HEAD:${source.replace("./", "")}`, ".claude-plugin", "skills");
	console.log(`${zip} from ${git("rev-parse", "--short", "HEAD")}`);
}
