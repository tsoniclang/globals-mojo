// Fails if a copied file differs from the commit of the source that form.json names.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { form, root, taken } from "../../scripts/take-form.mjs";

const reference = process.env.GLOBALS_JS ?? process.env.FORM_SOURCE ?? join(root, "..", form.source);
const checked = (...args) => execFileSync("git", ["-C", reference, ...args], { encoding: "utf8" }).trim();
assert.equal(checked("rev-parse", "HEAD"), form.commit, "Use the pinned reference checkout for tests");
assert.equal(checked("status", "--porcelain", "--", "contract", "src", "docs", "test", "tsonic.json"), "",
    "The contract checkout has uncommitted changes");
const different = form.files.filter(path => !taken(path).equals(readFileSync(join(root, path))));
for (const path of different) console.log(`FAIL ${path} differs from ${form.commit}`);
console.log(`${form.files.length - different.length} of ${form.files.length} copied files are equal`);
process.exitCode = different.length === 0 ? 0 : 1;
if (!different.length) {
    execFileSync(process.execPath, [join(reference, "test/architecture/structure.mjs"), root], { stdio: "inherit" });
}
