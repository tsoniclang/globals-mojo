import { appendFileSync, copyFileSync, cpSync, existsSync, mkdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { root } from "../../scripts/take-form.mjs";

// Use the actual provider and driver. Only this copy exports the private network modules.
export async function installed(folder, name, modules) {
    const driver = resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs"));
    const { runClient } = await import(pathToFileURL(driver));
    const provider = join(folder, name + "-library");
    const app = join(folder, name + "-app");
    mkdirSync(provider);
    mkdirSync(join(app, "src"), { recursive: true });
    for (const file of ["package.json", "tsonic.json", "src"]) {
        cpSync(join(root, file), join(provider, file), { recursive: true });
    }
    for (const module of modules) {
        appendFileSync(join(provider, "src/globals.ts"), `\nexport * from "./network/${module}";\n`);
    }
    const source = join(root, "test/network", name);
    for (const suffix of [".ts", ".mojo", ".rules.json"]) {
        if (existsSync(source + suffix)) copyFileSync(source + suffix, join(app, "src/main" + suffix));
    }
    if (existsSync(source + ".mojo")) writeFileSync(join(app, "src/__init__.mojo"), "");
    const result = await runClient(app, provider);
    if (!result.ok || result.code !== 0 || result.output || result.errors) {
        throw new Error(`${name} failed (${result.code})\n${result.output}${result.errors}`);
    }
    return result.command[0];
}
