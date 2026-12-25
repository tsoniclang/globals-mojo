import {
    console, NativeContext, Connection, TlsOptions, Selection, Selector, tlsContext,
    contextCertificates, contextKey, contextAlpn, tlsAuthorized, tlsAlpn, socketOpen,
    socketClose, socketBind, socketName, socketListen, acceptFrom, literal, addressPort
} from "js:globals";

declare function argument(index: uint32): string;
declare function fixture(name: string): string;
declare function sleep(ms: uint32): Task<void>;

async function reply(context: NativeContext, name: string, protocol: string): Task<Selection> {
    console.log("selecting");
    await sleep(5);
    if (name !== "localhost" || protocol !== "h2") throw new Error("wrong offer");
    return new Selection(context, "h2");
}

class Choose implements Selector {
    readonly context: NativeContext;
    constructor(context: NativeContext) { this.context = context; }

    select(name: string, offered: string[]): Task<Selection> {
        return reply(this.context, name, offered[0]);
    }
}

function settings(server: boolean, version: int32): NativeContext {
    const context = tlsContext(server, server, true, version, version);
    contextCertificates(context, fixture("ca.pem"), true);
    contextAlpn(context, [2, 104, 50]);
    if (server) {
        contextCertificates(context, fixture("signed.pem"), false);
        contextKey(context, fixture("key.pem"), "");
    }
    return context;
}

function verify(connection: Connection): void {
    const session = connection.session();
    if (session === null || !tlsAuthorized(session) || tlsAlpn(session) !== "h2") {
        throw new Error("authorization or protocol");
    }
}

async function serve(version: int32): Task<void> {
    const addr = literal("127.0.0.1", 0);
    if (addr === null) throw new Error("loopback");
    const listener = socketOpen(4, false);
    socketBind(listener, addr);
    socketListen(listener, 4);
    console.log(`port ${addressPort(socketName(listener, false))}`);
    const incoming = await acceptFrom(listener);
    socketClose(listener);
    const server = new Connection();
    const selector = new Shared<Selector>(new Choose(settings(true, version)));
    const options = new TlsOptions(tlsContext(true, false, false, version, version), "", "", selector);
    await server.accept(incoming, options);
    verify(server);
    let count: uint32 = 0;
    while (count < 16385) {
        const bytes = await server.read(16384);
        if (bytes === null) throw new Error("short input");
        for (const byte of bytes) {
            if (byte !== uint8(count === 0 ? 42 : 55)) throw new Error("different byte");
            count += 1;
        }
    }
    if (count !== 16385) throw new Error("extra data");
    await server.write([97, 99, 107, 10]);
    await server.close();
    console.log("received");
}

async function client(version: int32, port: uint16): Task<void> {
    const connection = new Connection();
    const options = new TlsOptions(settings(false, version), "localhost", "localhost", null);
    await connection.connect("127.0.0.1", port, options);
    verify(connection);
    await connection.write("GET / HTTP/1.0\r\n\r\n".toBytes());
    let prefix: uint8[] = [];
    while (true) {
        const bytes = await connection.read(16384);
        if (bytes === null) break;
        for (const byte of bytes) {
            if (prefix.count < 12) prefix.add(byte);
        }
    }
    if ((string.fromBytes(prefix) ?? "") !== "HTTP/1.0 200") throw new Error("wrong response");
    await connection.close();
    console.log("received");
}

async function abortLookup(): Task<void> {
    const connection = new Connection();
    const started = connection.connect("localhost", 0, null);
    connection.abort();
    try {
        await move(started);
    } catch (error) {
        if (error.message.startsWith("ABORT_ERR:")) return;
        throw move(error);
    }
    throw new Error("abort lost");
}

export async function main(): Task<void> {
    const role = argument(1);
    const version: int32 = argument(2) === "12" ? 0x303 : 0x304;
    if (role === "server") await serve(version);
    else if (role === "client") await client(version, uint16.parse(argument(3)) ?? 0);
    else await abortLookup();
}
