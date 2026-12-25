import { gzipSync, deflateSync, deflateRawSync, brotliCompressSync, createBrotliCompress, constants } from "node:zlib";
import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { once } from "node:events";
import { existsSync, readFileSync } from "node:fs";
import { createServer as plain } from "node:http";
import { createServer as secure } from "node:https";
import { join } from "node:path";
import { promisify } from "node:util";
import { installed } from "./check.mjs";

async function compressed() {
    const stream = createBrotliCompress({ params: { [constants.BROTLI_PARAM_QUALITY]: 2 } });
    const pieces = [];
    stream.on("data", chunk => pieces.push(chunk));
    const block = Buffer.alloc(1024 * 1024, 42);
    for (let i = 0; i < 1024; i++) {
        if (!stream.write(block)) await once(stream, "drain");
    }
    stream.end();
    await once(stream, "end");
    return Buffer.concat(pieces);
}

async function content(req, res) {
    const u = new URL(req.url, "http://127.0.0.1");
    if (u.pathname === "/echo") {
        const chunks = [];
        for await (const chunk of req) chunks.push(chunk);
        res.setHeader("content-type", "text/plain");
        res.end(req.method + ":" + Buffer.concat(chunks).toString("utf8"));
        return;
    }
    if (u.pathname === "/location") {
        req.resume();
        const raw = Number(u.searchParams.get("code"));
        const code = raw >= 300 && raw <= 399 ? raw : 302;
        res.writeHead(code, { location: "/echo" });
        res.end();
        return;
    }
    if (u.pathname === "/status") { res.writeHead(204); res.end(); return; }
    if (u.pathname === "/manual") {
        res.writeHead(302, { location: "/echo", "content-type": "text/plain" });
        res.end("manual");
        return;
    }
    if (u.pathname === "/loop") { res.writeHead(301, { location: "/loop" }); res.end(); return; }
    if (u.pathname === "/cookie") {
        res.setHeader("set-cookie", ["a=1; Path=/", "b=2; Path=/"]);
        res.setHeader("content-type", "text/plain");
        res.end("cookies");
        return;
    }
    if (u.pathname === "/members") {
        const first = gzipSync("one");
        const second = gzipSync("two");
        res.writeHead(200, { "content-encoding": "gzip" });
        res.write(Buffer.concat([first, second.subarray(0, 1)]));
        res.end(Buffer.concat([second.subarray(1), Buffer.from([0, 1])]));
        return;
    }
    if (u.pathname === "/raw") {
        res.writeHead(200, { "content-encoding": "deflate" });
        res.end(deflateRawSync("decoded"));
        return;
    }
    const pieces = u.pathname.slice(1).split("-");
    const enc = pieces.at(-1);
    if (["gzip", "deflate", "br"].includes(enc)) {
        if (req.headers["accept-encoding"] !== "gzip, deflate") {
            res.writeHead(400);
            res.end();
            return;
        }
        const body = enc === "gzip" ? gzipSync("decoded") : enc === "deflate" ? deflateSync("decoded") : brotliCompressSync("decoded");
        res.writeHead(200, { "content-encoding": enc, "content-type": "text/plain" });
        res.end(pieces[0] === "empty" ? undefined : pieces[0] === "short" ? body.subarray(0, -1) : body);
        return;
    }
    res.writeHead(404); res.end();
}

async function exercise(folder, prefix, app, mode) {
    const tls = mode === "pool";
    let connections = 0;
    const requests = [];
    const packed = mode === "large" ? await compressed() : null;
    const accept = async (request, response) => {
        if (mode === "large") {
            response.writeHead(200, { "content-encoding": "br" });
            return response.end(packed);
        }
        if (mode === "upload") {
            let size = 0;
            for await (const part of request) {
                size += part.length;
                if (part[0] !== 42 || part.at(-1) !== 42) return response.end("wrong content");
            }
            return response.end(size === 100000000 ? "received" : "short");
        }
        const chunks = [];
        for await (const chunk of request) chunks.push(chunk);
        requests.push(request.method + ":" + Buffer.concat(chunks).toString());
        const socket = request.socket;
        if (mode === "closed" && requests.length === 1) return response.end("ok", () => socket.end());
        if (request.url === "/next" && requests.length === 2 && mode !== "closed") {
            if (mode === "partial") return socket.end("HTT");
            return socket.destroy();
        }
        response.end("ok");
    };
    const server = tls
        ? secure({ key: readFileSync(join(folder, "key.pem")), cert: readFileSync(join(folder, "signed.pem")) }, accept)
        : plain(mode === "content" ? content : accept);
    server.on("connection", () => connections++);
    server.listen(0, "127.0.0.1");
    await once(server, "listening");
    try {
        const url = (tls ? "https" : "http") + "://127.0.0.1:" + server.address().port;
        const peak = join(folder, mode + ".peak");
        const measured = (mode === "large" || mode === "upload") && existsSync("/usr/bin/time");
        const timer = measured ? ["/usr/bin/time", "-o", peak, "-f", "%M"] : [];
        const [command, ...args] = [...prefix, ...timer, app, mode, url];
        const env = { ...process.env, SSL_CERT_FILE: join(folder, "ca.pem") };
        const { stdout, stderr } = await promisify(execFile)(command, args, { cwd: folder, env, timeout: 20000 });
        assert.equal(stdout + stderr, "");
        if (measured) {
            const kib = Number(readFileSync(peak, "utf8"));
            console.log(mode + " peak " + kib + " KiB");
            assert.ok(kib > 0 && kib < (mode === "large" ? 65536 : 175000), "excessive retained bytes");
        }
        if (["content", "large", "upload"].includes(mode)) return;
        const attempts = mode === "put" || mode === "get" ? 2 : 1;
        const expected = mode === "post" ? "POST:abc" : mode === "put" ? "PUT:abc" : "GET:";
        assert.deepEqual(requests, tls ? Array(100).fill("GET:") : ["GET:", ...Array(attempts).fill(expected)], mode);
        assert.equal(connections, attempts === 2 || mode === "closed" ? 2 : 1, mode);
    } finally {
        server.close();
        server.closeAllConnections();
    }
}

export async function checkFetch(folder, prefix) {
    const app = await installed(folder, "fetch", ["socket"], "peer");
    for (const mode of ["pool", "closed", "post", "partial", "get", "put", "content", "large", "upload"]) await exercise(folder, prefix, app, mode);
    console.log("Fetch reuse, closure and retry checks passed");
}
