import {
    console, NativeContext, Connection, TlsOptions, Selection, Selector, tlsContext,
    contextCertificates, contextKey, contextAlpn, tlsAuthorized, tlsAlpn, socketOpen,
    socketClose, socketBind, socketName, socketListen, acceptFrom, literal, addressText, addressPort,
    connectTo, within, socketDelay, NativeSocket, NativeAddress
} from "js:globals";

declare function argument(index: uint32): string;
declare function fixture(name: string): string;

async function reply(context: NativeContext, name: string, protocol: string, active: owned<Shared<Atomic<boolean>>>): Task<Selection> {
    console.log("selecting");
    active.value.store(true);
    try {
        await socketDelay(argument(1) === "cancel" ? 30000 : 5);
    } finally {
        active.value.store(false);
    }
    if (name !== "localhost" || protocol !== "h2") throw new Error("wrong offer");
    return new Selection(context, "h2");
}

class Choose implements Selector {
    readonly context: NativeContext;
    readonly active: Shared<Atomic<boolean>>;
    constructor(context: NativeContext, active: Shared<Atomic<boolean>>) {
        this.context = context;
        this.active = copy(active);
    }

    select(name: string, offered: string[]): Task<Selection> {
        return reply(this.context, name, offered[0], copy(this.active));
    }
}

function settings(server: boolean, version: int32, request: boolean): NativeContext {
    const context = tlsContext(server, request, true, version, version);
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

function listen(backlog: int32): NativeSocket {
    const addr = literal("127.0.0.1", 0);
    if (addr === null) throw new Error("loopback");
    const listener = socketOpen(4, false);
    socketBind(listener, addr);
    socketListen(listener, backlog);
    return listener;
}

async function accept(): Task<NativeSocket> {
    const listener = listen(4);
    console.log(`port ${addressPort(socketName(listener, false))}`);
    const incoming = await acceptFrom(listener);
    socketClose(listener);
    return incoming;
}

async function serve(version: int32, cancel: boolean): Task<void> {
    const incoming = await accept();
    const server = new Connection();
    const active = new Shared<Atomic<boolean>>(new Atomic<boolean>(false));
    const selector = new Shared<Selector>(new Choose(settings(true, version, true), active));
    const options = new TlsOptions(tlsContext(true, false, false, version, version), "", "", selector);
    const started = server.accept(incoming, options);
    if (cancel) {
        while (!active.value.load()) await socketDelay(1);
        server.abort();
        try {
            await move(started);
        } catch (error) {
            if (active.value.load() || !error.message.startsWith("ABORT_ERR:")) throw move(error);
            console.log("cancelled");
            return;
        }
        throw new Error("cancel lost");
    }
    await move(started);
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
    const options = new TlsOptions(settings(false, version, false), "localhost", "localhost", null);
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

async function writer(port: uint16): Task<void> {
    const client = new Connection();
    const options = new TlsOptions(settings(false, 0x304, false), "localhost", "localhost", null);
    await client.connect("127.0.0.1", port, options);
    let payload: uint8[] = [];
    payload.reserve(1048576);
    for (let i: uint32 = 0; i < 1048576; i += 1) payload.add(uint8(i % 251));
    await client.write(move(payload));
    if (client.bytesWritten() !== 1048576 || client.bytesRead() !== 0) throw new Error("wrong writer counts");
    await client.close();
}

async function delayedRead(): Task<void> {
    const listener = listen(1);
    const sending = writer(addressPort(socketName(listener, false)));
    const incoming = await acceptFrom(listener);
    socketClose(listener);
    const server = new Connection();
    await server.accept(incoming, new TlsOptions(settings(true, 0x304, false), "", "", null));
    await socketDelay(200);
    let count: uint32 = 0;
    while (true) {
        const bytes = await server.read(16384);
        if (bytes === null) break;
        for (const byte of bytes) {
            if (byte !== uint8(count % 251)) throw new Error("wrong writer byte");
            count += 1;
        }
    }
    if (count !== 1048576) throw new Error("wrong writer length");
    await server.close();
    await move(sending);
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

async function choices(first: NativeAddress, second: NativeAddress): Task<NativeAddress[]> {
    await socketDelay(0);
    return [first, second];
}

async function fallback(): Task<void> {
    const stalled = listen(1);
    const working = listen(1);
    const a = socketName(stalled, false);
    const b = socketName(working, false);
    // Darwin and Linux admit different counts for the same backlog.
    // Keep the queue full until the client has tried both addresses.
    let occupying: NativeSocket[] = [];
    while (true) {
        const socket = socketOpen(4, false);
        if (!await within(connectTo(socket, a), 40)) {
            socketClose(socket);
            break;
        }
        occupying.add(socket);
        if (occupying.count > 4) throw new Error("listener queue did not fill");
    }
    const client = new Connection();
    await client.connect(choices(a, b), null, 40);
    if (addressPort(socketName(client.socket(), true)) !== addressPort(b)) throw new Error("wrong address");
    client.abort();
    for (const socket of occupying) socketClose(socket);
    socketClose(stalled);
    socketClose(working);
}

async function occupiedLocal(destination: NativeAddress): Task<void> {
    const client = new Connection();
    try {
        await client.connect(choices(destination, destination), null, 100, destination);
    } catch (error) {
        if (error.message.startsWith("EADDRINUSE:")) return;
        throw move(error);
    }
    client.abort();
    throw new Error("ignored local bind");
}

async function halfClose(): Task<void> {
    const listener = listen(1);
    const destination = socketName(listener, false);
    await occupiedLocal(destination);
    const local = literal("127.0.0.1", 0);
    if (local === null) throw new Error("no local address");
    const client = new Connection();
    const pending = acceptFrom(listener);
    await client.connect(choices(destination, destination), null, 100, local);
    const server = new Connection();
    const accepted = await move(pending);
    await server.accept(accepted, null);
    socketClose(listener);
    if (addressText(socketName(server.socket(), true)) !== "127.0.0.1") throw new Error("local address");
    const sent = client.write([1, 2, 3]);
    const ended = client.end();
    await move(sent);
    await move(ended);
    if (client.bytesWritten() !== 3) throw new Error("write count");
    while (true) {
        const data = await server.read(2);
        if (data === null) break;
    }
    if (server.bytesRead() !== 3) throw new Error("truncated write");
    await server.write([4]);
    const data = await client.read(1);
    if (data === null || data[0] !== 4) throw new Error("half-close lost reply");
    server.abort();
    client.abort();
}

async function earlyAnswer(large: boolean): Task<void> {
    const incoming = await accept();
    const server = new Connection();
    await server.accept(incoming, null);
    const first = await server.read(1);
    if (first === null || first[0] !== 42) throw new Error("missing request");
    let answer: uint8[] = [];
    const count: uint32 = large ? 1048576 : 1;
    while (answer.count < count) answer.add(97);
    await server.write(move(answer));
    console.log("closing");
    await server.close();
    if (!server.closed()) throw new Error("not closed");
    console.log("closed");
}

export async function main(): Task<void> {
    const role = argument(1);
    const version: int32 = argument(2) === "12" ? 0x303 : 0x304;
    if (role === "server" || role === "cancel") await serve(version, role === "cancel");
    else if (role === "writer") await delayedRead();
    else if (role === "plain" || role === "large") await earlyAnswer(role === "large");
    else if (role === "client") await client(version, uint16.parse(argument(3)) ?? 0);
    else {
        await abortLookup();
        await fallback();
        await halfClose();
    }
}
