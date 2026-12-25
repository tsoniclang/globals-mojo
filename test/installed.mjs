// Run the target-specific clients with the same installation as the shared ones.
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { root } from "../scripts/take-form.mjs";

const driver = resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs"));
const { runClient } = await import(pathToFileURL(driver));
const cases = join(root, "test/mojo");
const selected = process.argv.slice(2);
const names = readdirSync(cases).filter(file => file.endsWith(".ts") &&
    (!selected.length || selected.includes(file.slice(0, -3))));
if (!names.length) throw new Error("No installed clients selected");
mkdirSync(join(root, ".temp"), { recursive: true });
for (const name of names) {
    const folder = mkdtempSync(join(root, ".temp/installed-"));
    try {
        mkdirSync(join(folder, "src"));
        copyFileSync(join(cases, name), join(folder, "src/main.ts"));
        const stem = name.slice(0, -3);
        if (existsSync(join(cases, stem + ".mojo"))) {
            copyFileSync(join(cases, "__init__.mojo"), join(folder, "src/__init__.mojo"));
            for (const ext of [".mojo", ".rules.json"]) {
                copyFileSync(join(cases, stem + ext), join(folder, "src/main" + ext));
            }
        }
        const { ok, code, errors, output } = await runClient(folder, root);
        const control = join(cases, stem + ".out");
        const expected = existsSync(control) ? readFileSync(control, "utf8") : "";
        if (!ok || code !== 0 || errors || output !== expected) throw new Error(`${name} exit ${code}\n${output}${errors}`);
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
}
console.log(`${names.length} target-specific installed clients passed`);
