// Builds each program of test/native against the native files in src, runs it and compares its output.
//   node test/native.mjs [NAME…]
// MOJO is the command of Mojo 1.3.0. FORM_SOURCE is the folder of globals-js. Each build and run has a memory limit.
import { execFile } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync } from "node:fs";
import { join } from "node:path";
import { domainToASCII } from "node:url";
import { root, taken } from "../scripts/take-form.mjs";

const mojo = process.env.MOJO ?? "mojo";
const limits = ["--user", "--scope", "-q", "-p", "MemoryMax=6G", "-p", "MemorySwapMax=0", "timeout", "300"];
const recorded = path => taken(`contract/cases/${path}`).toString();

function localTimes(zone) {
    process.env.TZ = zone;
    const made = (year, month, day, hours, minutes, seconds, milliseconds) => {
        const date = new Date(2000, 0, 1);
        date.setFullYear(year, month, day);
        date.setHours(hours, minutes, seconds, milliseconds);
        const value = date.getTime();
        return value !== value ? "null" : `${value}`;
    };
    return [
        `${new Date(0).getTimezoneOffset()} ${new Date(1_720_000_000_000).getTimezoneOffset()}`,
        made(2024, 0, 1, 0, 0, 0, 0), made(2024, 12, 1, 0, 0, 0, 0), made(2024, 0, 0, 0, 0, 0, -1),
        made(1969, 11, 31, 23, 59, 59, 999), made(99, 0, 1, 12, 0, 0, 0), made(2147483647, 0, 1, 0, 0, 0, 0),
        made(275760, 11, 1, 0, 0, 0, 0), made(2024, 0, 1, 0, 0, 2147483647, 2147483647)
    ].join("\n") + "\n";
}

// Node accepts the invalid punycode of the last name; UTS 46 and libidn2 refuse it.
const domains = ["Bücher.example", "ＥＸＡＭＰＬＥ.com", "faß.de", "例え.テスト", "xn--bcher-kva.de", "xn--a.com"];
const zones = ["Asia/Kolkata", "America/New_York"];

const programs = {
    console: [{ expected: recorded("console/lines.out"), errors: "error: hidden\n" }],
    math: [{ expected: recorded("math/limits.out") + recorded("math/roots-and-rounding.out") }],
    date: [{ expected: "after 2026: True\nadvances: True\n" }],
    localtime: zones.map(zone => ({ zone, expected: localTimes(zone) })),
    performance: [{ expected: "now: True\norigin: True\nb mark 2.0 0.0\na measure 1.0 3.0\n1\nERR_OUT_OF_RANGE: no entry 7\n" }],
    domain: [{ expected: domains.map(name => name === "xn--a.com" ? "null" : domainToASCII(name) || "null").join("\n") + "\n" }]
};

function run(program, inputs, environment = {}) {
    return new Promise(done => execFile(program, inputs, { env: { ...process.env, ...environment }, maxBuffer: 16 * 1024 * 1024 },
        (error, output, errors) => done({ ok: error === null, output, errors })));
}

async function check(name, folder) {
    const binary = join(folder, name);
    const built = await run("systemd-run", [...limits, mojo, "build", "-I", join(root, "src"), join(root, "test/native", `test_${name}.mojo`), "-o", binary]);
    if (!built.ok) return built.output + built.errors;
    const wrong = [];
    for (const { zone, expected, errors } of programs[name]) {
        const result = await run("systemd-run", [...limits, binary], zone === undefined ? {} : { TZ: zone });
        if (!result.ok || result.output !== expected || (errors !== undefined && result.errors !== errors)) {
            wrong.push(`${zone ?? ""} wanted:\n${expected}is:\n${result.output}${result.errors}`);
        }
    }
    return wrong.length === 0 ? null : wrong.join("\n");
}

const names = Object.keys(programs).filter(name => process.argv.length < 3 || process.argv.includes(name));
mkdirSync(join(root, ".temp"), { recursive: true });
const folder = mkdtempSync(join(root, ".temp/native-")), failed = [];
let next = 0;
// Two builds at a time: other work uses this computer.
await Promise.all(Array.from({ length: 2 }, async () => {
    while (next < names.length) {
        const name = names[next++], reason = await check(name, folder);
        if (reason !== null) failed.push(`FAIL ${name}\n${reason}`);
    }
}));
rmSync(folder, { recursive: true });
for (const text of failed) console.log(text);
console.log(`${names.length - failed.length} of ${names.length} programs passed`);
process.exitCode = failed.length === 0 ? 0 : 1;
