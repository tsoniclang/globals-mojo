import { gzipSync, deflateSync, brotliCompressSync } from "node:zlib";
import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { once } from "node:events";
import { readFileSync } from "node:fs";
import { createServer as plain } from "node:http";
import { createServer as secure } from "node:https";
import { join } from "node:path";
import { promisify } from "node:util";
import { installed } from "./check.mjs";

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
    const enc = { "/gzip": "gzip", "/deflate": "deflate", "/br": "br" }[u.pathname];
    if (enc) {
        if (req.headers["accept-encoding"] !== "gzip, deflate") {
            res.writeHead(400);
            res.end();
            return;
        }
        const body = enc === "gzip" ? gzipSync("decoded") : enc === "deflate" ? deflateSync("decoded") : brotliCompressSync("decoded");
        res.writeHead(200, { "content-encoding": enc, "content-type": "text/plain" });
        res.end(body);
        return;
    }
    res.writeHead(404); res.end();
}

async function exercise(folder, prefix, app, mode) {
    const tls = mode === "pool";
    let connections = 0;
    const requests = [];
    const accept = async (request, response) => {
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
        const [command, ...args] = [...prefix, app, mode, url];
        const env = { ...process.env, SSL_CERT_FILE: join(folder, "ca.pem") };
        const { stdout, stderr } = await promisify(execFile)(command, args, { cwd: folder, env, timeout: 20000 });
        assert.equal(stdout + stderr, "");
        if (mode === "content") return;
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
    for (const mode of ["pool", "closed", "post", "partial", "get", "put", "content"]) await exercise(folder, prefix, app, mode);
    console.log("Fetch reuse, closure and retry checks passed");
}
