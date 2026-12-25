import { createHash } from "node:crypto";
import { strict as assert } from "node:assert";
import { execFile } from "node:child_process";
import { once } from "node:events";
import { existsSync, readFileSync } from "node:fs";
import { createServer as plain } from "node:http";
import { createServer as secure } from "node:https";
import { join } from "node:path";
import { promisify } from "node:util";
import { installed } from "./check.mjs";

const invalid = [
    ["split ping", "0900", 1002],
    ["long ping", "897e007e", 1002],
    ["reserved bit", "c100", 1002],
    ["unknown opcode", "8300", 1002],
    ["masked server frame", "818012345678", 1002],
    ["lone continuation", "8000", 1002],
    ["new message during fragment", "0101618200", 1002],
    ["nonminimal length", "817e0001", 1002],
    ["negative length", "827f8000000000000000", 1002],
    ["short close", "880100", 1002],
    ["reserved 1005", "880203ed", 1002],
    ["reserved 1006", "880203ee", 1002],
    ["reserved 1015", "880203f7", 1002],
    ["invalid reason", "880303e8ff", 1007],
    ["invalid text", "8101ff", 1007],
    ["invalid split text", "0101e2800220ac", 1007],
    ["oversize", "827f0000000008000001", 1009],
    ["oversize across fragments", "020101807f0000000008000000", 1009]
];

async function reply(reader, opcode, hex) {
    let data = Buffer.alloc(0);
    const wanted = Buffer.from(hex, "hex");
    while (data.length < 6 + wanted.length) {
        const part = await reader.next();
        assert.equal(part.done, false, "missing response");
        data = Buffer.concat([data, part.value]);
    }
    assert.equal(data[0], 128 | opcode);
    assert.equal(data[1], 128 | wanted.length);
    assert.equal(data.length, 6 + wanted.length);
    for (let i = 0; i < wanted.length; i++) assert.equal(data[6 + i] ^ data[2 + i % 4], wanted[i]);
}

async function fragmented(socket, response, reader) {
    const count = 1000000;
    const frames = Buffer.alloc(count * 3);
    for (let i = 0; i < count; i++) {
        const offset = i * 3;
        frames[offset] = (i === count - 1 ? 0x80 : 0x00) | (i === 0 ? 0x02 : 0x00);
        frames[offset + 1] = 0x01;
        frames[offset + 2] = i & 0xff;
    }
    socket.write(Buffer.concat([response, frames, Buffer.from("880203e8", "hex")]));
    await reply(reader, 8, "03e8");
}

async function peer(request, socket, mode, hex, code) {
    if (mode === "refused" && !hex) {
        socket.end("HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        return;
    }
    assert.equal(request.url, "/path?query");
    assert.equal(request.headers["sec-websocket-protocol"], "one, two");
    const key = request.headers["sec-websocket-key"];
    assert.equal(Buffer.from(key, "base64").length, 16);
    const accept = createHash("sha1").update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest("base64");
    const response = Buffer.from([
        "HTTP/1.1 101 Switching Protocols", "Connection: keep-alive, Upgrade",
        "Upgrade: websocket", "Sec-WebSocket-Protocol: two", "Sec-WebSocket-Accept: " + accept, "", ""
    ].join("\r\n"));
    if (mode === "refused") {
        socket.end(response.toString().replace(hex[0], hex[1]));
        return;
    }
    if (mode === "blocked" || mode === "received") {
        socket.pause();
        if (mode === "blocked") socket.write(response);
        else {
            // A valid peer close arrives before the blocked writer can reply.
            socket.write(Buffer.concat([response, Buffer.from("88050bb9656e64", "hex")]));
            await new Promise(done => setTimeout(done, 300));
            socket.destroy();
        }
        return;
    }
    const reader = socket[Symbol.asyncIterator]();
    if (mode === "good") {
        socket.write(Buffer.concat([response, Buffer.from("0101e2890170", "hex")]));
        await reply(reader, 10, "70");
        socket.write(Buffer.from("8a00800282ac880203e8", "hex"));
        await reply(reader, 8, "03e8");
    } else if (mode === "timeout") {
        socket.write(response);
        await reply(reader, 8, "0bb9646f6e65");
        const start = performance.now();
        assert.ok((await reader.next()).done);
        assert.ok(performance.now() - start >= 4700, "closed before the reply deadline");
    } else if (mode === "large") {
        await fragmented(socket, response, reader);
    } else if (mode === "pings") {
        const pings = Buffer.alloc(30);
        for (let i = 0; i < 10; i++) {
            pings[i * 3] = 0x89;
            pings[i * 3 + 1] = 0x01;
            pings[i * 3 + 2] = i;
        }
        socket.write(Buffer.concat([response, pings]));
        await reply(reader, 10, "09");
        socket.write(Buffer.from("880203e8", "hex"));
        await reply(reader, 8, "03e8");
    } else {
        socket.write(Buffer.concat([response, Buffer.from(hex, "hex")]));
        await reply(reader, 8, code.toString(16).padStart(4, "0"));
    }
    socket.end();
}

async function exercise(folder, prefix, app, mode, { name = mode, hex, code } = {}) {
    const tls = mode === "good";
    const server = tls
        ? secure({ key: readFileSync(join(folder, "key.pem")), cert: readFileSync(join(folder, "signed.pem")) })
        : plain();
    server.listen(0, "127.0.0.1");
    await once(server, "listening");
    const upgrade = once(server, "upgrade");
    const address = (tls ? "wss://" : "ws://") + "127.0.0.1:" + server.address().port + "/path?query";
    const peak = join(folder, "fragments.peak");
    const measured = mode === "large" && existsSync("/usr/bin/time");
    const timer = measured ? ["/usr/bin/time", "-o", peak, "-f", "%M"] : [];
    const [command, ...args] = [...prefix, ...timer, app, mode, address];
    const env = { ...process.env, SSL_CERT_FILE: join(folder, "ca.pem") };
    let client;
    try {
        const check = upgrade.then(([request, socket]) => {
            client = socket;
            socket.on("error", () => socket.destroy());
            return peer(request, socket, mode, hex, code);
        });
        const start = performance.now();
        const program = promisify(execFile)(command, args, { cwd: folder, env, timeout: 13000 });
        const [result] = await Promise.all([program, check]);
        assert.equal(result.stdout + result.stderr, "");
        if (mode === "blocked") {
            const elapsed = performance.now() - start;
            assert.ok(elapsed >= 4700 && elapsed < 9000, "close deadline missed");
        }
        if (measured) {
            const kib = Number(readFileSync(peak, "utf8"));
            console.log("one million fragments peak " + kib + " KiB");
            assert.ok(kib > 0 && kib < 32768, "excessive retained fragments");
        }
    } catch (error) {
        throw new Error(name + ": " + error.message);
    } finally {
        client?.destroy();
        server.closeAllConnections();
        server.close();
    }
}

export async function checkWebSocket(folder, prefix) {
    const app = await installed(folder, "websocket", [], "peer");
    await exercise(folder, prefix, app, "good");
    await exercise(folder, prefix, app, "refused");
    await exercise(folder, prefix, app, "refused", {
        name: "wrong key", hex: ["Accept: ", "Accept: !"]
    });
    await exercise(folder, prefix, app, "refused", {
        name: "unoffered protocol", hex: ["Protocol: two", "Protocol: other"]
    });
    await exercise(folder, prefix, app, "refused", {
        name: "unoffered extension", hex: ["Protocol: two", "Protocol: two\r\nSec-WebSocket-Extensions: fake"]
    });
    for (const [name, hex, code] of invalid) await exercise(folder, prefix, app, "bad", { name, hex, code });
    for (const mode of ["pings", "large", "received", "timeout", "blocked"]) {
        await exercise(folder, prefix, app, mode);
    }
    console.log("WebSocket fragments, rejection and close checks passed");
}
