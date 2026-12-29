// Run the target-specific clients with the same installation as the shared ones.
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { cryptoClient } from "../platform/interchange.mjs";
import { core } from "../platform/groups.mjs";
import { root } from "../../scripts/take-form.mjs";

async function multipart(output) {
    const type = output.split("\n", 1)[0];
    const boundary = type.match(/^multipart\/form-data; boundary=([-a-zA-Z0-9]+)$/)?.[1];
    if (!boundary) throw new Error("Missing or invalid multipart boundary");
    const form = new FormData();
    form.append('na"mé;tag\nkey', "a\rb\nc\r\nd");
    form.append("f", "✓");
    form.append("file", new Blob([Uint8Array.of(0, 255)], { type: "text/plain" }), 'δ"\r\n.txt');
    const body = new Response(form);
    const nodeBoundary = body.headers.get("content-type").split("boundary=")[1];
    const raw = Buffer.from(await body.bytes()).toString("latin1").replaceAll(nodeBoundary, boundary);
    const bytes = Buffer.from(raw, "latin1");
    return type + "\n" + [...bytes].join(",") + ",\n";
}

const driver = resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs"));
const { runClient } = await import(pathToFileURL(driver));
const cases = join(root, "test/platform");
async function releaseClient(folder, source) {
    const reference = process.env.GLOBALS_JS ?? process.env.FORM_SOURCE ?? join(root, "../globals-js");
    const { withFetch } = await import(pathToFileURL(join(reference, "test/network/fetch.mjs")));
    return withFetch(url => {
        writeFileSync(source, readFileSync(source, "utf8").replace("http://127.0.0.1:0", url));
        return runClient(folder, root);
    });
}

const selected = process.argv.slice(2);
const names = [...readdirSync(cases, { recursive: true }), "conversions.ts", "interchange.ts"].filter(file => file.endsWith(".ts") &&
    (!selected.length || selected.includes(file.slice(0, -3))));
if (!names.length) throw new Error("No installed clients selected");
mkdirSync(join(root, ".temp"), { recursive: true });
for (const name of names) {
    const folder = mkdtempSync(join(root, ".temp/installed-"));
    try {
        mkdirSync(join(folder, "src"));
        const source = join(folder, "src/main.ts");
        const exchange = name === "interchange.ts" ? await cryptoClient() : undefined;
        if (exchange) writeFileSync(source, exchange.source);
        else if (name === "conversions.ts") writeFileSync(source, core.program);
        else copyFileSync(join(cases, name), source);
        const stem = name.slice(0, -3);
        if (existsSync(join(cases, stem + ".mojo"))) {
            copyFileSync(join(cases, "__init__.mojo"), join(folder, "src/__init__.mojo"));
            for (const ext of [".mojo", ".rules.json"]) {
                copyFileSync(join(cases, stem + ext), join(folder, "src/main" + ext));
            }
        }
        const { ok, code, errors, output } = stem === "release"
            ? await releaseClient(folder, source) : await runClient(folder, root);
        if (stem === "observer-error") {
            if (!ok || code !== 1 || output !== "first\nsecond\n" || !errors.startsWith("Error: observer failure\n")) {
                throw new Error(`Observer failure exit ${code}\n${output}${errors}`);
            }
            continue;
        }
        if (exchange) {
            if (!ok || code !== 0 || errors) throw new Error(`Interchange failed with exit ${code}\n${errors}`);
            await exchange.check(output);
            continue;
        }
        const control = join(cases, stem + ".out");
        let expected = existsSync(control) ? readFileSync(control, "utf8") : "";
        if (stem === "lookup" && output === "EAI_AGAIN: resolver unavailable\n") {
            console.log(output.trim());
            expected = output;
        }
        if (stem === "conversions") expected = core.inputs.map(core.expected).join("\n") + "\n";
        if (ok && code === 0 && !errors && stem === "fetch") expected = await multipart(output);
        if (!ok || code !== 0 || errors || output !== expected) throw new Error(`${name} exit ${code}\n${output}${errors}`);
        if (stem === "conversions") console.log(`${core.inputs.length} URI and Base64 comparisons passed`);
    } finally {
        rmSync(folder, { recursive: true, force: true });
    }
}
console.log(`${names.length} target-specific installed clients passed`);
