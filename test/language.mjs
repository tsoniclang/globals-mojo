// Builds the modules that are written in the language with tsonic-js and compares their results with those of Node.
//   node test/language.mjs
// TSONIC_JS is the start file of tsonic-js. FORM_SOURCE is the folder of globals-js.
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { root, taken } from "../scripts/take-form.mjs";
import { groups } from "./language/groups.mjs";

const compiler = resolve(process.env.TSONIC_JS ?? join(root, "..", "tsonic-js/dist/start.mjs"));
const rule = count => ({ fails: true, reenters: false, thread: "program", requires: "nothing", inputs: Array(count).fill({}) });

// The native files that the modules need on JavaScript. The names of the domains are not tested here.
function natives(folder) {
    for (const name of ["console", "math", "date"]) {
        writeFileSync(join(folder, name + ".mjs"), taken(`src/${name}.mjs`));
        const rules = JSON.parse(taken(`src/${name}.rules.json`));
        const here = JSON.parse(readFileSync(join(root, "src", name + ".rules.json")));
        const shared = Object.entries(rules).filter(([key]) => Object.hasOwn(here, key));
        writeFileSync(join(folder, name + ".rules.json"), JSON.stringify(Object.fromEntries(shared)));
    }
    mkdirSync(join(folder, "intl"));
    writeFileSync(join(folder, "intl/shared.mjs"), taken("src/intl/shared.mjs"));
    writeFileSync(join(folder, "url/host.mjs"), "export function nativeDomainToAscii(domain) { return domain; }\n");
    writeFileSync(join(folder, "url/host.rules.json"), JSON.stringify({ nativeDomainToAscii: rule(1) }));
}

function build(program) {
    mkdirSync(join(root, ".temp"), { recursive: true });
    const folder = mkdtempSync(join(root, ".temp/language-"));
    cpSync(join(root, "src"), join(folder, "src"), { recursive: true, filter: path => !/(?:\.(?:mojo|rules\.json)|\/(?:globals|performance)\.ts)$/.test(path) });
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
