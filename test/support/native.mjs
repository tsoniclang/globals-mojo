// Builds each program of test/native and test/network against the native files in src, runs it and compares its output.
//   node test/support/native.mjs [NAME…]
// MOJO is the command of Mojo 1.3.0. FORM_SOURCE is the folder of globals-js. Each build and run has a memory limit.
import { execFile } from "node:child_process";
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { constants } from "node:os";
import { domainToASCII, domainToUnicode } from "node:url";
import { checkExchange } from "../network/exchange.mjs";
import { checkFetch } from "../network/fetch.mjs";
import { checkWebSocket } from "../network/websocket.mjs";
import { installed } from "../network/check.mjs";
import { preparePeers, checkPeers } from "../network/peers.mjs";
import { checkIntl } from "../platform/intl.mjs";
import { numbers } from "../platform/numbers.mjs";
import { root, taken } from "../../scripts/take-form.mjs";

const mojo = process.env.TSONIC_MOJO ?? process.env.MOJO ?? "mojo";
const limits = ["--user", "--scope", "-q", "-p", "MemoryMax=6G", "-p", "MemorySwapMax=0", "-p", "TasksMax=200", "-p", "CPUQuota=300%", "timeout", "300"];
const mac = process.platform === "darwin";
const local = !mac && process.env.TSONIC_MOJO_SCOPE === "inherit";
if (local) {
    const path = readFileSync("/proc/self/cgroup", "utf8").trim().split("::")[1];
    const limit = file => Number(readFileSync(join("/sys/fs/cgroup", path, file), "utf8"));
    const affinity = readFileSync("/proc/self/status", "utf8").match(/^Cpus_allowed_list:\s*(.+)$/m)[1];
    const cores = affinity.split(",").reduce((total, span) => {
        const [low, high = low] = span.split("-").map(Number);
        return total + high - low + 1;
    }, 0);
    if (!(limit("memory.max") <= 14 * 2 ** 30 && limit("memory.swap.max") === 0 &&
        Number.isFinite(limit("pids.max")) && cores <= 8)) {
        throw new Error("Inherited scope requires a task limit, no swap and at most eight cores and 14 GiB");
    }
}
const driver = resolve(process.env.TSONIC_DRIVER ?? join(root, "../tsonic-mojo/test/support/client.mjs"));
const mojoRoot = process.env.TSONIC_MOJO_ROOT ?? resolve(dirname(driver), "../..");
const { memoryCheck } = await import(join(mojoRoot, "test/support/build.mjs"));
const launcher = mac ? process.execPath : local ? "timeout" : "systemd-run";
function prefixFor(seconds) {
    return mac ? [join(mojoRoot, "test/support/darwin.mjs"), String(seconds), "6144"] : local ? ["300"] : limits;
}
const prefix = prefixFor(300);

function networkLimit(seconds) {
    // The Darwin supervisor starts the deadline once it has a slot.
    return { prefix: [launcher, ...prefixFor(seconds)], timeout: mac ? 0 : seconds * 1000 };
}

const recorded = path => taken(`contract/cases/${path}`).toString();

function localLabel(line) {
    return line.replace(/ \([^)\n]+\)$/gm, " (zone)");
}

function localTimes(zone) {
    const previous = process.env.TZ;
    process.env.TZ = zone;
    try {
        const lines = [-3000000000000, -1, 0, 1720000000000, 1710037800000, 1730597400000].flatMap(value => {
            const utc = new Date(value);
            const local = new Date(utc.getUTCFullYear(), utc.getUTCMonth(), utc.getUTCDate(), utc.getUTCHours(),
                utc.getUTCMinutes(), utc.getUTCSeconds(), utc.getUTCMilliseconds());
            const wall = Date.UTC(utc.getFullYear(), utc.getMonth(), utc.getDate(), utc.getHours(),
                utc.getMinutes(), utc.getSeconds(), utc.getMilliseconds());
            return [`${(wall - value) / 1000} ${local.getTime()}`, localLabel(utc.toString()), localLabel(utc.toTimeString())];
        });
        return [...lines, new Date(0).toUTCString()].join("\n") + "\n";
    } finally {
        if (previous === undefined) delete process.env.TZ;
        else process.env.TZ = previous;
    }
}

const domains = ["Bücher.example", "ＥＸＡＭＰＬＥ.com", "faß.de", "例え.テスト", "xn--bcher-kva.de", "xn--a.ß.de",
    "💡.com", "ς.gr", "ab--é.de", "-é-.de", "مثال1١", "a‌b.com", "é" + "z".repeat(130) + ".test"];
const zones = ["Asia/Kolkata", "America/New_York", "Europe/Paris", "Europe/Dublin", "Pacific/Apia"];

const programs = {
    blob: [{ expected: "" }],
    base64: [{ expected: "" }],
    brotli: [{ expected: "" }],
    compression: [{ expected: "" }],
    join: [{ expected: "" }],
    pool: [{ expected: "" }],
    frames: [{ expected: "" }],
    number: [{ args: numbers, expected: "" }],
    pipe: [{ expected: "" }],
    errno: [{ expected: Object.entries(constants.errno).map(([name, code]) => `${name} ${code}\n`).join("") }],
    openssl: [{ expected: "" }],
    socket: [{ expected: "" }],
    tls: [{ expected: "" }],
    console: [{ expected: recorded("console/lines.out"), errors: "error: hidden\n" }],
    math: [{ expected: "" }],
    intl: [{ expected: "" }],
    date: [{ expected: "after 2026: True\nadvances: True\n" }],
    localtime: zones.map(zone => ({ zone, expected: localTimes(zone) })),
    performance: [{ expected: "now: True\norigin: True\nb mark 2.0 0.0\na measure 1.0 3.0\n1\nERR_OUT_OF_RANGE: no entry 7\n" }],
    domain: [{ expected: domains.map(name => domainToASCII(name) ? domainToASCII(name) + " " + domainToUnicode(name) : "null").join("\n") + "\n" }]
};

function run(program, inputs, environment = {}, cwd = root) {
    return new Promise(done => execFile(program, inputs, { cwd, env: { ...process.env, ...environment }, maxBuffer: 16 * 1024 * 1024 },
        (error, output, errors) => done({ ok: error === null, output, errors })));
}

async function check(name, folder) {
    console.log(process.platform, name, "optimized");
    const binary = join(folder, name);
    const source = name === "socket" || name === "tls" ? join(root, "test/network", name + ".mojo") : join(root, "test/native", name + ".mojo");
    const built = await run(launcher, [...prefix, mojo, "build", ...(mac ? ["-j", "1"] : []), "-I", root, "-I", folder, source, "-o", binary]);
    if (!built.ok) return built.output + built.errors;
    const wrong = [];
    for (const { zone, expected, errors, args = [] } of programs[name]) {
        const result = await run(launcher, [...prefix, binary, ...args], zone === undefined ? {} : { TZ: zone }, folder);
        if (result.ok && name === "intl") {
            checkIntl(result.output);
            continue;
        }
        const output = name === "localtime" ? localLabel(result.output) : result.output;
        if (!result.ok || output !== expected || (errors !== undefined && result.errors !== errors)) {
            wrong.push(`${zone ?? ""} wanted:\n${expected}is:\n${result.output}${result.errors}`);
        }
    }
    if (name === "socket" && memoryCheck().leaks) {
        console.log(process.platform, name, "leaks with MallocScribble and MallocStackLogging");
        const result = await run(launcher, [...prefix, "--leaks", binary], {}, folder);
        if (!result.ok) wrong.push("leaks\n" + result.output + result.errors);
    }
    return wrong.length === 0 ? null : wrong.join("\n");
}

const selected = name => process.argv.length < 3 || process.argv.includes(name);
const names = Object.keys(programs).filter(selected);
mkdirSync(join(root, ".temp"), { recursive: true });
const folder = mkdtempSync(join(root, ".temp/native-")), failed = [];
if (names.includes("tls") || selected("exchange") || selected("fetch") || selected("websocket")) {
    await preparePeers((command, args, cwd) => run(launcher, [...prefix, command, ...args], {}, cwd), folder);
}
if (names.includes("socket") || names.includes("tls") || names.includes("performance") || names.includes("pool")) {
    const runtime = resolve(dirname(driver), "../../dist/mojo/tsonic_runtime");
    const target = join(folder, "tsonic_runtime");
    mkdirSync(target);
    writeFileSync(join(target, "__init__.mojo"), "");
    for (const file of readdirSync(runtime)) {
        if (file.endsWith(".mojo") && file !== "__init__.mojo") symlinkSync(join(runtime, file), join(target, file));
    }
}
let next = 0;
// Two builds at a time: other work uses this computer.
await Promise.all(Array.from({ length: 2 }, async () => {
    while (next < names.length) {
        const name = names[next++], reason = await check(name, folder);
        if (reason !== null) failed.push(`FAIL ${name}\n${reason}`);
    }
}));
if (names.includes("tls") && !failed.length) await checkPeers(folder, networkLimit(20));
if (selected("shutdown")) {
    const app = await installed(folder, "shutdown", [], "peer");
    for (const mode of ["derive", "generate"]) {
        for (let attempt = 1; attempt <= 100; attempt++) {
            const result = await run(launcher, [...prefix, app, mode], {}, folder);
            if (!result.ok || result.output || result.errors) {
                throw new Error(`${mode} exit ${attempt} failed\n${result.output}${result.errors}`);
            }
        }
        console.log(`100 clean exits after ${mode}`);
    }
    names.push("shutdown");
}
if (selected("framing")) {
    await installed(folder, "framing", ["headers", "framing", "write"]);
    console.log("Installed HTTP framing checks passed");
    names.push("framing");
}
if (selected("fetch")) {
    await checkFetch(folder, networkLimit(20));
    names.push("fetch");
}
if (selected("websocket")) {
    await checkWebSocket(folder, networkLimit(13));
    names.push("websocket");
}
if (selected("exchange")) {
    await checkExchange(folder, networkLimit(15));
    names.push("exchange");
}
rmSync(folder, { recursive: true });
for (const text of failed) console.log(text);
console.log(`${names.length - failed.length} of ${names.length} programs passed`);
process.exitCode = failed.length === 0 ? 0 : 1;
