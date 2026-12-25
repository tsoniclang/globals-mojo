import { NativeAddress, addressFamily, lookup } from "./address";
import { NativeSocket, connectTo, socketOpen, socketClose, socketEnd, discard, readFrom, writeTo } from "./socket";
import { Secure, TlsOptions, NativeSession, establish, readSecure, writeSecure, closeSecure, notify } from "./tls";
import { Waiters } from "../streams/wait";
import { Turns, interruptible, within } from "./turns";

export const defaultAttemptLimit: uint32 = 500;
const handshakeLimit: uint32 = 120_000;
const closeLimit: uint32 = 2_000;

class Link {
    socket: NativeSocket | null;
    secure: Secure | null;
    opening: boolean;
    ready: boolean;

    constructor() {
        this.socket = null;
        this.secure = null;
        this.opening = false;
        this.ready = false;
    }
}

class Channel implements Copyable {
    readonly state: Shared<Mutex<Link>>;
    readonly changed: Waiters;
    readonly closed: Shared<Atomic<boolean>>;
    readonly retired: Shared<Atomic<boolean>>;
    readonly reader: Turns;
    readonly writer: Turns;

    constructor() {
        this.state = new Shared<Mutex<Link>>(new Mutex<Link>(new Link()));
        this.changed = new Waiters();
        this.closed = new Shared<Atomic<boolean>>(new Atomic<boolean>(false));
        this.retired = new Shared<Atomic<boolean>>(new Atomic<boolean>(false));
        this.reader = new Turns();
        this.writer = new Turns();
    }

    check(): void {
        if (this.closed.value.load()) throw new Error("ABORT_ERR: Connection aborted");
    }

    start(): void {
        this.check();
        using guard = this.state.value.lock();
        if (guard.value.opening) throw new Error("ERR_SOCKET_ALREADY_BOUND: Connection already started");
        guard.value.opening = true;
    }

    attach(socket: NativeSocket): void {
        this.check();
        using guard = this.state.value.lock();
        guard.value.socket = socket;
    }

    ready(secure: Secure | null): void {
        this.check();
        using guard = this.state.value.lock();
        guard.value.secure = copy(secure);
        guard.value.ready = true;
    }

    connected(): boolean {
        using guard = this.state.value.lock();
        return guard.value.ready;
    }

    transport(): NativeSocket {
        this.check();
        using guard = this.state.value.lock();
        const socket = guard.value.socket;
        if (!guard.value.ready || socket === null) throw new Error("ENOTCONN: Connection is not ready");
        return socket;
    }

    tls(): Secure | null {
        using guard = this.state.value.lock();
        return copy(guard.value.secure);
    }

    abort(): void {
        if (this.closed.value.load()) return;
        this.closed.value.store(true);
        {
            using guard = this.state.value.lock();
            const socket = guard.value.socket;
            if (socket !== null) socketClose(socket);
            guard.value.secure = null;
            guard.value.socket = null;
        }
        this.changed.wake();
    }
}

async function negotiate(
    channel: owned<Channel>, socket: NativeSocket, options: owned<TlsOptions | null>, server: boolean
): Task<void> {
    if (options === null) {
        channel.ready(null);
        return;
    }
    const secure = new Secure(socket, options, channel.retired);
    const handshake = establish(copy(secure), copy(options), copy(channel.changed), copy(channel.closed));
    if (server) {
        if (!await within(move(handshake), handshakeLimit)) {
            throw new Error("ERR_TLS_HANDSHAKE_TIMEOUT: TLS handshake timeout");
        }
    } else {
        await move(handshake);
    }
    channel.ready(secure);
}

async function attempt(
    channel: owned<Channel>, address: NativeAddress, limit: uint32 | null
): Task<NativeSocket | null> {
    const socket = socketOpen(addressFamily(address), false);
    let connected = false;
    try {
        channel.attach(socket);
        const pending = connectTo(socket, address);
        if (limit === null) await move(pending);
        else if (!await within(move(pending), limit)) return null;
        connected = true;
        return socket;
    } finally {
        if (!connected) socketClose(socket);
    }
}

async function open(
    channel: owned<Channel>, found: owned<Task<NativeAddress[]>>, options: owned<TlsOptions | null>, limit: uint32
): Task<void> {
    channel.start();
    let ready = false;
    try {
        const addresses = await interruptible<NativeAddress[]>(move(found), copy(channel.changed), copy(channel.closed));
        let index: uint32 = 0;
        while (index < addresses.count) {
            channel.check();
            const address = addresses[index];
            index += 1;
            const last = index === addresses.count;
            let socket: NativeSocket | null = null;
            try {
                socket = await attempt(copy(channel), address, last ? null : limit);
            } catch (error) {
                if (last) throw move(error);
                continue;
            }
            if (socket === null) continue;
            await negotiate(copy(channel), socket, move(options), false);
            ready = true;
            return;
        }
        throw new Error("ENOTFOUND: No address for this host");
    } finally {
        if (!ready) channel.abort();
    }
}

async function accept(channel: owned<Channel>, socket: NativeSocket, options: owned<TlsOptions | null>): Task<void> {
    channel.start();
    let ready = false;
    try {
        channel.attach(socket);
        await negotiate(copy(channel), socket, move(options), true);
        ready = true;
    } finally {
        if (!ready) channel.abort();
    }
}

async function read(channel: owned<Channel>, count: uint32): Task<uint8[] | null> {
    const ticket = channel.reader.join();
    try {
        const wait = channel.reader.wait(ticket);
        if (wait !== null) await move(wait);
        const socket = channel.transport();
        const secure = channel.tls();
        if (secure === null) return await readFrom(socket, count);
        return await readSecure(move(secure), count);
    } finally {
        channel.reader.leave(ticket);
    }
}

async function write(channel: owned<Channel>, bytes: owned<uint8[]>, keepInput: boolean): Task<void> {
    const ticket = channel.writer.join();
    let started = false;
    let done = false;
    try {
        const wait = channel.writer.wait(ticket);
        if (wait !== null) await move(wait);
        const socket = channel.transport();
        const secure = channel.tls();
        if (channel.retired.value.load()) throw new Error("EPIPE: Output is closed");
        started = true;
        if (secure === null) await writeTo(socket, move(bytes));
        else await writeSecure(move(secure), move(bytes));
        done = true;
    } finally {
        channel.writer.leave(ticket);
        if (started && !done) {
            if (keepInput) channel.retired.value.store(true);
            else channel.abort();
        }
    }
}

async function drain(channel: owned<Channel>): Task<void> {
    const socket = channel.transport();
    const secure = channel.tls();
    if (secure !== null && !channel.retired.value.load()) await closeSecure(move(secure));
    socketEnd(socket, true);
    const ticket = channel.reader.join();
    try {
        const wait = channel.reader.wait(ticket);
        if (wait !== null) await move(wait);
        await discard(socket);
    } finally {
        channel.reader.leave(ticket);
    }
}

async function close(channel: owned<Channel>): Task<void> {
    if (channel.closed.value.load()) return;
    const ticket = channel.writer.join();
    try {
        const wait = channel.writer.wait(ticket);
        if (wait !== null) await move(wait);
        if (channel.closed.value.load()) return;
        if (channel.connected()) await within(drain(copy(channel)), closeLimit);
    } finally {
        channel.writer.leave(ticket);
        channel.abort();
    }
}

export class Connection implements Copyable {
    private readonly channel: Channel;

    constructor() { this.channel = new Channel(); }

    connect(host: string, port: uint16, tls: TlsOptions | null): Task<void> {
        return this.connect(lookup(host, port, 0, false, 0), tls, defaultAttemptLimit);
    }

    connect(found: owned<Task<NativeAddress[]>>, tls: TlsOptions | null, limit: uint32): Task<void> {
        return open(copy(this.channel), move(found), copy(tls), limit);
    }

    accept(socket: NativeSocket, tls: TlsOptions | null): Task<void> {
        return accept(copy(this.channel), socket, copy(tls));
    }

    socket(): NativeSocket { return this.channel.transport(); }

    session(): NativeSession | null {
        const secure = this.channel.tls();
        return secure === null ? null : secure.session;
    }

    read(count: uint32): Task<uint8[] | null> { return read(copy(this.channel), count); }
    write(data: owned<uint8[]>): Task<void> { return write(copy(this.channel), move(data), false); }
    upload(data: owned<uint8[]>): Task<void> { return write(copy(this.channel), move(data), true); }
    retire(): void { this.channel.retired.value.store(true); }
    finishResponse(): void {
        try {
            const secure = this.channel.tls();
            if (secure !== null && !this.channel.retired.value.load()) notify(secure);
        } catch {
            // The final response is complete even if the alert cannot be sent.
        } finally {
            this.channel.abort();
        }
    }

    close(): Task<void> { return close(copy(this.channel)); }
    abort(): void { this.channel.abort(); }
    closed(): boolean { return this.channel.closed.value.load(); }
}
