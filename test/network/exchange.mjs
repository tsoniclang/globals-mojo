import { strict as assert } from "node:assert";
import { createServer as plain } from "node:http";
import { createServer as secure } from "node:https";
import { createServer as raw } from "node:net";
import { once } from "node:events";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { installed } from "./check.mjs";

function echo(request, response) {
    response.writeHead(200);
    response.flushHeaders();
    request.pipe(response);
}

function peer(folder, mode) {
    if (mode === "echo") return plain(echo);
    if (mode === "secure") {
        const key = readFileSync(join(folder, "key.pem")), cert = readFileSync(join(folder, "signed.pem"));
        return secure({ key, cert }, echo);
    }
    return raw(socket => {
        // The producer-before-head and cancellation tests close the peer deliberately.
        socket.on("error", error => {
            if (!["ECONNRESET", "EPIPE"].includes(error.code)) throw error;
        });
        socket.once("data", () => {
            if (mode === "before") return;
            if (mode === "upgrade") {
                socket.write("HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 103 Hints\r\n\r\n"
                    + "HTTP/1.1 101 Switch\r\nConnection: Upgrade\r\nUpgrade: local\r\n\r\nabc");
                return;
            }
            socket.pause();
            if (mode === "early") {
                socket.end("HTTP/1.1 413 Too Large\r\nContent-Length: 2\r\n\r\nAA");
                return;
            }
            socket.write("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\n");
            if (mode === "silent") socket.write("AA");
            if (mode === "truncated") setTimeout(() => socket.resetAndDestroy(), 30);
            if (mode === "after") setTimeout(() => socket.end("AA"), 300);
            if (mode === "reset" || mode === "late") socket.write("AA", () => setTimeout(() => {
                if (!socket.destroyed) socket.resetAndDestroy();
            }, 30));
        });
    });
}

export async function exercise(folder, prefix, app, mode) {
    const server = peer(folder, mode);
    const open = new Set();
    server.on("connection", socket => {
        open.add(socket);
        socket.once("close", () => open.delete(socket));
    });
    server.listen(0, "127.0.0.1");
    await once(server, "listening");
    try {
        const [command, ...args] = [...prefix, app, mode, String(server.address().port)];
        const start = performance.now();
        const { stdout, stderr } = await promisify(execFile)(command, args, { cwd: folder, timeout: 15000, maxBuffer: 65536 });
        if (mode === "early") assert.ok(performance.now() - start < 6000, "413 delayed by an unfinished upload");
        assert.equal(stdout + stderr, "");
    } finally {
        for (const socket of open) socket.destroy();
        server.close();
    }
}

export async function checkExchange(folder, prefix) {
    const app = await installed(folder, "exchange", ["headers", "connection", "http", "socket", "context"], "peer");
    for (const mode of ["echo", "secure", "early", "before", "after", "abort", "drop", "reset", "late", "truncated", "silent", "upgrade"]) {
        await exercise(folder, prefix, app, mode);
    }
    console.log("Twelve installed HTTP exchanges passed");
}
