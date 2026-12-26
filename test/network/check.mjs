import { appendFileSync, copyFileSync, cpSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { root } from "../../scripts/take-form.mjs";

// Use the actual provider and driver. Only this copy exports the private network modules.
export async function installed(folder, name, modules, native = name) {
    const driver = resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs"));
    const { runClient } = await import(pathToFileURL(driver));
    const provider = join(folder, name + "-library");
    const app = join(folder, name + "-app");
    mkdirSync(provider);
    mkdirSync(join(app, "src"), { recursive: true });
    const { files } = JSON.parse(readFileSync(join(root, "package.json"), "utf8"));
    for (const file of ["package.json", ...files]) {
        cpSync(join(root, file), join(provider, file), { recursive: true });
    }
    for (const module of modules) {
        if (module === "http") {
            appendFileSync(join(provider, "src/network/http.ts"), "\nexport { exchange };\n");
        }
        const bindings = module === "http" ? "{ Request as HttpRequest, Response as HttpResponse, request, exchange, Body, Upgrade, Information }" : "*";
        appendFileSync(join(provider, "src/globals.ts"), `\nexport ${bindings} from "./network/${module}";\n`);
    }
    copyFileSync(join(root, "test/network", name + ".ts"), join(app, "src/main.ts"));
    const source = join(root, "test/network", native);
    for (const suffix of [".mojo", ".rules.json"]) {
        if (existsSync(source + suffix)) copyFileSync(source + suffix, join(app, "src/main" + suffix));
    }
    if (existsSync(source + ".mojo")) writeFileSync(join(app, "src/__init__.mojo"), "");
    const result = await runClient(app, provider);
    if (!result.ok || result.code !== 0 || result.output || result.errors) {
        throw new Error(`${name} failed (${result.code})\n${result.output}${result.errors}`);
    }
    return result.command[0];
}

// Both commands measure the child process with getrusage. Darwin reports bytes.
export function peakCommand(path) {
    if (!existsSync("/usr/bin/time")) return [];
    return ["/usr/bin/time", "-o", path, ...(process.platform === "darwin" ? ["-l"] : ["-f", "%M"])];
}

export function peakKiB(path) {
    const text = readFileSync(path, "utf8");
    if (process.platform !== "darwin") return Number(text);
    const line = text.match(/^\s*(\d+)\s+maximum resident set size\s*$/m);
    if (!line) throw new Error("Missing maximum resident set size in " + path);
    return Number(line[1]) / 1024;
}
