// Run the target-specific clients with the same installation as the shared ones.
import { copyFileSync, mkdirSync, mkdtempSync, readdirSync, rmSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { root } from "../scripts/take-form.mjs";

const driver = resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs"));
const { runClient } = await import(pathToFileURL(driver));
const cases = join(root, "test/mojo");
const names = readdirSync(cases).filter(file => file.endsWith(".ts"));
mkdirSync(join(root, ".temp"), { recursive: true });
for (const name of names) {
    const folder = mkdtempSync(join(root, ".temp/installed-"));
    try {
        mkdirSync(join(folder, "src"));
        copyFileSync(join(cases, name), join(folder, "src/main.ts"));
        const { ok, code, errors, output } = await runClient(folder, root);
        if (!ok || code !== 0 || errors || output) throw new Error(`${name} exit ${code}\n${output}${errors}`);
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
}
console.log(`${names.length} target-specific installed clients passed`);
