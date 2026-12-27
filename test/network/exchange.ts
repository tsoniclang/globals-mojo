import {
    Body, Connection, performance, HttpRequest, Header, Head, Information, request, exchange, socketDelay,
    TlsOptions, tlsContext, contextCertificates
} from "js:globals";

declare function argument(index: uint32): string;
declare function fixture(name: string): string;

async function* source(
    mode: owned<string>, released: owned<Shared<Atomic<boolean>>>, count: owned<Shared<Atomic<uint32>>>
): AsyncSequence<uint8[]> {
    try {
        if (mode === "before") throw new Error("broken producer");
        if (mode === "after") {
            await socketDelay(100);
            throw new Error("late producer error");
        }
        if (mode === "echo" || mode === "secure") await socketDelay(50);
        const limit: uint32 = mode === "echo" || mode === "secure" ? 64 : 6400;
        let i: uint32 = 0;
        while (i < limit) {
            let bytes: uint8[] = [];
            bytes.resize(16384, 65);
            i += 1;
            count.value.store(i);
            yield move(bytes);
        }
    } finally {
        released.value.store(true);
    }
}

async function total(input: owned<Body>, target: uint32): Task<void> {
    let amount: uint32 = 0;
    while (true) {
        const bytes = await input.read();
        if (bytes === null) break;
        for (const byte of bytes) if (byte !== 65) throw new Error("wrong response bytes");
        amount += bytes.count;
    }
    if (amount !== target) throw new Error(`unexpected body length ${amount}`);
}

async function run(
    mode: string, connection: owned<Connection>, released: owned<Shared<Atomic<boolean>>>, count: owned<Shared<Atomic<uint32>>>
): Task<void> {
    const bytes = source(copy(mode), copy(released), copy(count));
    const input = new HttpRequest("POST", "/", [new Header("Host", "localhost")], move(bytes));
    const response = await request(connection, move(input));
    const { status, body } = move(response);
    if (mode === "drop") return;
    if (mode === "late") await socketDelay(100);
    if (mode === "abort") {
        body.abort();
        try {
            await body.read();
        } catch (error) {
            if (error.message.startsWith("ABORT_ERR:")) return;
            throw move(error);
        }
        throw new Error("read after abort");
    }
    if (mode === "early" && status !== 413) throw new Error("missing rejection");
    if (mode !== "early" && status !== 200) throw new Error("missing early response");
    const expected: uint32 = mode === "echo" || mode === "secure" ? 1048576 : 2;
    const start = performance.now();
    await total(move(body), expected);
    if (mode === "silent" && performance.now() - start >= 100.0) throw new Error("last read waited for peer");
}

class Notices implements Information {
    readonly count: Shared<Atomic<uint32>>;

    constructor(count: Shared<Atomic<uint32>>) { this.count = copy(count); }

    deliver(head: owned<Head>): void {
        if (head.status !== (this.count.value.load() === 0 ? uint32(100) : uint32(103))) {
            throw new Error("informational order");
        }
        this.count.value.store(this.count.value.load() + 1);
    }
}

async function upgraded(connection: owned<Connection>): Task<void> {
    const input = new HttpRequest("GET", "/", [new Header("Host", "localhost"),
        new Header("Upgrade", "local"), new Header("Connection", "upgrade")], null);
    const count = new Shared<Atomic<uint32>>(new Atomic<uint32>(0));
    const response = await exchange(copy(connection), move(input), new Notices(count));
    if (count.value.load() !== 2 || response.status !== 101) throw new Error("missing upgrade");
    const { connection: peer, bytes } = response.body.upgrade();
    let all = move(bytes);
    while (all.count < 3) {
        const more = await peer.read(3);
        if (more === null) throw new Error("missing upgrade bytes");
        all = [...move(all), ...move(more)];
    }
    if ((string.fromBytes(all) ?? "") !== "abc") throw new Error("lost upgrade bytes");
    peer.abort();
}

function settings(mode: string): TlsOptions | null {
    if (mode !== "secure" && mode !== "pool") return null;
    const ctx = tlsContext(false, false, true, 0x303, 0x304);
    contextCertificates(ctx, fixture("ca.pem"), true);
    return new TlsOptions(ctx, "localhost", "localhost", null);
}

function get(): HttpRequest {
    return new HttpRequest("GET", "/", [new Header("Host", "localhost")], null);
}

async function pool(first: owned<Connection>): Task<void> {
    let current = move(first);
    for (let i: uint32 = 0; i < 100; i += 1) {
        if (current.bytesRead() !== 0) throw new Error("lease kept counters");
        const answer = await request(current, get());
        if (current.bytesRead() === 0 || answer.status !== 200) throw new Error("answer not counted");
        const { body } = move(answer);
        await total(move(body), 2);
        const idle = current.detach();
        if (idle === null || !current.closed()) throw new Error("connection refused at request " + `${i}`);
        const next = Connection.restore(move(idle));
        current.abort();
        if (!next.idle()) throw new Error("stale transport");
        current = move(next);
    }
    await current.close();
}

async function stale(connection: owned<Connection>, mode: string): Task<void> {
    if (mode === "dirty" || mode === "closed") {
        const response = await request(connection, get());
        const { body } = move(response);
        await total(move(body), 2);
        await socketDelay(100);
        if (connection.idle() || connection.detach() !== null || !connection.closed()) {
            throw new Error("stale socket passed probe");
        }
        return;
    }
    try {
        await request(connection, get());
    } catch (error) {
        if (!error.message.startsWith("HPE_")) throw move(error);
        if (connection.bytesRead() !== (mode === "partial" ? uint64(3) : uint64(0))) throw new Error("partial head count");
        return;
    }
    throw new Error("accepted missing or incomplete head");
}

export async function main(): Task<void> {
    const mode = argument(1);
    if (mode === "") return;
    const connection = new Connection();
    const released = new Shared<Atomic<boolean>>(new Atomic<boolean>(false));
    const count = new Shared<Atomic<uint32>>(new Atomic<uint32>(0));
    await connection.connect("127.0.0.1", uint16.parse(argument(2)) ?? 0, settings(mode));
    if (mode === "pool") {
        await pool(copy(connection));
        return;
    }
    if (mode === "empty" || mode === "partial" || mode === "dirty" || mode === "closed") {
        await stale(copy(connection), mode);
        return;
    }
    if (mode === "upgrade") {
        await upgraded(copy(connection));
        return;
    }
    try {
        await run(mode, copy(connection), copy(released), copy(count));
        if (mode === "before" || mode === "truncated") throw new Error("failure missing");
    } catch (error) {
        if (mode === "truncated") {
            if (!error.message.startsWith("ECONNRESET:")) throw move(error);
        } else if (mode !== "before" || error.message !== "broken producer") throw move(error);
    }
    if (!released.value.load()) throw new Error("producer not released");
    if (mode === "echo" || mode === "secure") {
        if (count.value.load() !== 64) throw new Error("producer stopped at early answer");
    } else if (count.value.load() === 6400 || !connection.closed()) {
        throw new Error("unfinished upload kept alive");
    }
    connection.abort();
}
