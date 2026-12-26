// Builds the modules that are written in the language with tsonic-js and compares their results with those of Node.
//   node test/support/language.mjs
// TSONIC_JS is the start file of tsonic-js. FORM_SOURCE is the folder of globals-js.
import { execFileSync, spawnSync } from "node:child_process";
import { copyFileSync, cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { root, taken } from "../../scripts/take-form.mjs";
import { groups } from "../language/groups.mjs";

const compiler = resolve(process.env.TSONIC_JS ?? join(root, "..", "tsonic-js/dist/start.mjs"));

// The native files that the modules need on JavaScript. The URL parser uses the Node domain conversion.
function natives(folder) {
    for (const name of ["console", "date"]) {
        writeFileSync(join(folder, name + ".mjs"), taken(`src/${name}.mjs`));
        const rules = JSON.parse(taken(`src/${name}.rules.json`));
        const here = JSON.parse(readFileSync(join(root, "src", name + ".rules.json")));
        const shared = Object.entries(rules).filter(([key]) => Object.hasOwn(here, key));
        writeFileSync(join(folder, name + ".rules.json"), JSON.stringify(Object.fromEntries(shared)));
    }
    mkdirSync(join(folder, "intl"), { recursive: true });
    writeFileSync(join(folder, "intl/options.mjs"), taken("src/intl/options.mjs"));
    writeFileSync(join(folder, "intl/icu.mjs"), "export function common() { return Intl; }\n");
    for (const path of ["intl/icu.rules.json", "url/host.rules.json"]) {
        copyFileSync(join(root, "src", path), join(folder, path));
    }
    writeFileSync(join(folder, "url/host.mjs"), `import { domainToASCII, domainToUnicode } from "node:url";
export function nativeDomainToAscii(service, domain) { return domainToASCII(domain) || null; }
export function nativeDomainToUnicode(service, domain) { return domainToUnicode(domain) || null; }
`);
}

function build(program) {
    mkdirSync(join(root, ".temp"), { recursive: true });
    const folder = mkdtempSync(join(root, ".temp/language-"));
    cpSync(join(root, "src"), join(folder, "src"), { recursive: true, filter: path => !/(?:\.(?:mojo|rules\.json)|\/(?:globals|performance|math|number)\.ts)$/.test(path) });
    natives(join(folder, "src"));
    writeFileSync(join(folder, "src/main.ts"), program);
    writeFileSync(join(folder, "tsonic.json"), JSON.stringify({ main: "src/main.ts", targets: ["js"] }));
    writeFileSync(join(folder, "package.json"), JSON.stringify({ private: true, type: "module" }));
    execFileSync(process.execPath, [compiler, "build"], { cwd: folder, stdio: "pipe", timeout: 120000, maxBuffer: 16 * 1024 * 1024 });
    const output = execFileSync(process.execPath, ["out/js/start.mjs"], { cwd: folder, timeout: 30000, maxBuffer: 16 * 1024 * 1024 });
    rmSync(folder, { recursive: true });
    return output.toString();
}

let failures = 0;
for (const { name, program, expected, inputs } of groups) {
    let lines;
    try {
        lines = build(program).split("\n").slice(0, -1);
    } catch (error) {
        console.log(`FAIL ${name}: ${error.stdout}${error.stderr}`);
        failures++;
        continue;
    }
    const wanted = inputs.map(expected);
    let wrong = Math.max(0, lines.length - wanted.length);
    for (let index = 0; index < wanted.length; index++) {
        if (lines[index] === wanted[index]) continue;
        if (++wrong <= 12) console.log(`${name} ${JSON.stringify(inputs[index])}\n  wanted ${JSON.stringify(wanted[index])}\n  is     ${JSON.stringify(lines[index])}`);
    }
    console.log(`${name}: ${wanted.length - wrong} of ${wanted.length}`);
    failures += wrong;
}
process.exitCode = failures === 0 ? 0 : 1;


const reference = resolve(process.env.GLOBALS_JS ?? process.env.FORM_SOURCE ?? join(root, "../globals-js"));
const env = { ...process.env, TSONIC_PROVIDER: root,
    TSONIC_DRIVER: resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs")) };
for (const script of ["contract/scope", "support/run"]) {
    // Each Darwin client has a deadline that excludes time queued for a slot.
    const guarded = process.platform === "darwin" && !script.startsWith("contract/");
    const result = spawnSync(process.execPath, [join(reference, "test", script + ".mjs"), ...process.argv.slice(2)],
        { env, timeout: guarded ? 0 : 3600000, maxBuffer: 16 * 1024 * 1024, encoding: "utf8" });
    if (result.error) throw result.error;
    process.stdout.write(result.stdout);
    process.stderr.write(result.stderr);
    if (result.status !== 0) process.exitCode = 1;
}
