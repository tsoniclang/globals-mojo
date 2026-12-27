import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { connect as tcp } from "node:net";
import { once } from "node:events";
import { createHash, X509Certificate } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { connect, createServer } from "node:tls";
import { installed } from "./check.mjs";

// All certificate material stays in the private directory of this run.
export async function preparePeers(run, folder) {
    const subject = "/CN=localhost";
    const names = "subjectAltName=DNS:localhost,IP:127.0.0.1";
    const key = ["-newkey", "ec", "-pkeyopt", "ec_paramgen_curve:P-256", "-noenc"];
    const commands = [
        ["req", ...key, "-x509", "-days", "2", "-subj", subject, "-addext", names, "-keyout", "key.pem", "-out", "cert.pem"],
        ["x509", "-in", "cert.pem", "-signkey", "key.pem", "-not_before", "20200101000000Z",
            "-not_after", "20200102000000Z", "-out", "expired.pem"],
        ["pkcs12", "-export", "-inkey", "key.pem", "-in", "cert.pem", "-passout", "pass:fixture", "-out", "identity.p12"],
        ["req", ...key, "-x509", "-days", "2", "-subj", "/CN=local test authority",
            "-addext", "basicConstraints=critical,CA:TRUE", "-keyout", "ca.key", "-out", "ca.pem"],
        ["req", "-new", "-key", "key.pem", "-subj", subject, "-addext", names, "-out", "peer.csr"],
        ["x509", "-req", "-in", "peer.csr", "-copy_extensions", "copy", "-CA", "ca.pem",
            "-CAkey", "ca.key", "-days", "2", "-out", "signed.pem"]
    ];
    for (const args of commands) {
        const result = await run("openssl", args, folder);
        if (!result.ok) throw new Error("Local TLS setup failed. " + result.errors);
    }
    const der = path => new X509Certificate(readFileSync(join(folder, path))).raw;
    for (const strict of [0, 1]) {
        const id = createHash("sha256").update(Buffer.from([1, strict]))
            .update(der("ca.pem")).update(der("cert.pem")).digest();
        writeFileSync(join(folder, "policy-" + strict), id);
    }
}

const body = Buffer.concat([Buffer.of(42), Buffer.alloc(16384, 55)]);
const request = "GET / HTTP/1.0\r\n\r\n";

function launch(folder, { prefix, timeout }, tool, args, input) {
    const [program, ...params] = [...prefix, tool, ...args];
    const ended = Promise.withResolvers(), port = Promise.withResolvers();
    const proc = execFile(program, params, { cwd: folder, timeout, maxBuffer: 1024 * 1024 },
        (error, out, err) => ended.resolve({ error, out, err }));
    let text = "";
    proc.stdout.on("data", chunk => {
        text += chunk;
        const match = text.match(/(?:^|\n)(?:port |ACCEPT 127\.0\.0\.1:)(\d+)\r?\n/);
        if (match) port.resolve(Number(match[1]));
    });
    proc.stdin.on("error", error => ended.resolve({ error, out: "", err: "" }));
    proc.stdin.end(input);
    async function output() {
        const { error, out, err } = await ended.promise;
        if (error) throw new Error(tool + " " + args.join(" ") + "\n" + error.message + "\n" + out + err);
        return out;
    }
    async function listening() {
        return Promise.race([port.promise, output().then(() => { throw new Error("Peer closed before listen"); })]);
    }
    return { output, listening };
}

function credentials(folder, version) {
    const protocol = version === "12" ? "TLSv1.2" : "TLSv1.3";
    return {
        key: readFileSync(join(folder, "key.pem")), cert: readFileSync(join(folder, "signed.pem")),
        ca: readFileSync(join(folder, "ca.pem")), ALPNProtocols: ["h2"],
        maxVersion: protocol, minVersion: protocol
    };
}

async function nodeServer(certs, client) {
    const received = Promise.withResolvers();
    const server = createServer(certs, socket => {
        socket.setTimeout(12000, () => socket.destroy());
        let data = "";
        socket.on("error", error => received.resolve(error));
        socket.on("data", part => {
            data += part;
            if (data.includes("\r\n\r\n")) socket.end("HTTP/1.0 200 OK\r\n\r\n");
        });
        socket.on("close", () => received.resolve([socket.alpnProtocol, socket.servername, data]));
    });
    server.on("tlsClientError", error => received.resolve(error));
    server.listen(0, "127.0.0.1");
    await once(server, "listening");
    try {
        await client(server.address().port);
        assert.deepEqual(await received.promise, ["h2", "localhost", request]);
    } finally {
        server.close();
    }
}

async function nodeClient(certs, port) {
    const socket = connect({ host: "127.0.0.1", servername: "localhost", port, ...certs });
    socket.setTimeout(12000, () => socket.destroy(new Error("client timeout")));
    let data = "";
    socket.on("data", chunk => { data += chunk; });
    try {
        await once(socket, "secureConnect");
        assert.equal(socket.alpnProtocol, "h2");
        assert.equal(socket.authorized, true);
        socket.write(body.subarray(0, 1));
        socket.write(body.subarray(1));
        await once(socket, "end");
        assert.equal(data, "ack\n");
    } finally {
        socket.destroy();
    }
}

async function exercise(run, app, certs, version) {
    const client = async port => {
        const test = run(app, ["client", version, String(port)]);
        assert.equal(await test.output(), "received\n");
    };
    await nodeServer(certs, client);
    const options = [version === "12" ? "-tls1_2" : "-tls1_3", "-cert", "signed.pem", "-key", "key.pem", "-alpn", "h2"];
    const server = run("openssl", ["s_server", "-accept", "127.0.0.1:0", "-www", "-naccept", "1", ...options]);
    await client(await server.listening());
    await server.output();
    for (const node of [true, false]) {
        const test = run(app, ["server", version]);
        const port = await test.listening();
        if (node) {
            await nodeClient(certs, port);
        } else {
            const peer = run("openssl", ["s_client", "-connect", "127.0.0.1:" + port, "-quiet", "-ign_eof",
                "-servername", "localhost", "-verify_hostname", "localhost", "-CAfile", "ca.pem", "-verify_return_error",
                ...options], body);
            assert.equal(await peer.output(), "ack\n");
        }
        assert.equal(await test.output(), `port ${port}\nselecting\nreceived\n`);
    }
}

async function closeCase(run, app, mode) {
    const large = mode === "large";
    const test = run(app, [large ? "large" : "plain"]);
    const port = await test.listening();
    const socket = tcp({ host: "127.0.0.1", port, allowHalfOpen: true });
    socket.setTimeout(8000, () => socket.destroy(new Error("timeout waiting for half-close")));
    const chunks = [];
    socket.on("data", bytes => chunks.push(bytes));
    const reset = [];
    socket.on("error", error => reset.push(error.code));
    let interval;
    try {
        await once(socket, "connect");
        const start = performance.now();
        const fin = once(socket, "end");
        if (large) socket.end(Buffer.alloc(1048576, 42));
        else socket.write(Buffer.of(42));
        if (mode === "continuous") interval = setInterval(() => socket.write(Buffer.alloc(2048)), 5);
        await fin;
        assert.deepEqual(Buffer.concat(chunks), Buffer.alloc(large ? 1048576 : 1, 97));
        assert.equal(await test.output(), `port ${port}\nclosing\nclosed\n`);
        const elapsed = performance.now() - start;
        if (!large) assert.ok(elapsed >= 1800 && elapsed < 6000, `${mode} took ${elapsed} ms`);
        if (mode !== "continuous") assert.deepEqual(reset, []);
    } finally {
        clearInterval(interval);
        socket.destroy();
    }
}

async function cancelledSelection(run, app, certs, version) {
    const test = run(app, ["cancel", version]);
    const port = await test.listening();
    const socket = connect({ host: "127.0.0.1", servername: "localhost", port, ...certs });
    const failed = once(socket, "error");
    socket.setTimeout(8000, () => socket.destroy(new Error("abort during selection timed out")));
    try {
        const [problem] = await failed;
        assert.equal(problem.code, "ECONNRESET");
        assert.equal(await test.output(), `port ${port}\nselecting\ncancelled\n`);
    } finally {
        socket.destroy();
    }
}

export async function checkPeers(folder, limits) {
    const app = await installed(folder, "peer", ["address", "socket", "context", "tls", "connection", "turns"]);
    const run = (tool, args, input) => launch(folder, limits, tool, args, input);
    for (const mode of ["silent", "continuous", "large"]) await closeCase(run, app, mode);
    assert.equal(await run(app, ["writer"]).output(), "received\n");
    console.log("Three plain close cases and the delayed TLS 1.3 writer passed");
    for (const version of ["12", "13"]) {
        await cancelledSelection(run, app, credentials(folder, version), version);
        await exercise(run, app, credentials(folder, version), version);
        console.log("TLS 1." + version.at(-1) + " passed against Node and OpenSSL in both roles");
    }
}
