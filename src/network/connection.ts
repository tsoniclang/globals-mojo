import { NativeAddress, addressFamily, lookup } from "./address";
import { NativeSocket, connectTo, socketOpen, socketClose, readFrom, writeTo } from "./socket";
import { Secure, TlsOptions, NativeSession, establish, readSecure, writeSecure, closeSecure } from "./tls";
import { Waiters } from "../streams/wait";
import { Turns, interruptible } from "./turns";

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
    readonly reader: Turns;
    readonly writer: Turns;

    constructor() {
        this.state = new Shared<Mutex<Link>>(new Mutex<Link>(new Link()));
        this.changed = new Waiters();
        this.closed = new Shared<Atomic<boolean>>(new Atomic<boolean>(false));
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

async function negotiate(channel: owned<Channel>, socket: NativeSocket, options: owned<TlsOptions | null>): Task<void> {
    if (options === null) {
        channel.ready(null);
        return;
    }
    const secure = new Secure(socket, options);
    await establish(copy(secure), copy(options), copy(channel.changed), copy(channel.closed));
    channel.ready(secure);
}

async function open(
    channel: owned<Channel>, host: string, port: uint16, options: owned<TlsOptions | null>
): Task<void> {
    channel.start();
    let ready = false;
    try {
        const found = lookup(host, port, 0, false, 0);
        const addresses = await interruptible<NativeAddress[]>(move(found), copy(channel.changed), copy(channel.closed));
        let index: uint32 = 0;
        while (index < addresses.count) {
            channel.check();
            const address = addresses[index];
            const socket = socketOpen(addressFamily(address), false);
            channel.attach(socket);
            try {
                await connectTo(socket, address);
            } catch (error) {
                socketClose(socket);
                index += 1;
                if (index === addresses.count) throw move(error);
                continue;
            }
            await negotiate(copy(channel), socket, move(options));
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
        await negotiate(copy(channel), socket, move(options));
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

async function write(channel: owned<Channel>, bytes: owned<uint8[]>): Task<void> {
    const ticket = channel.writer.join();
    let started = false;
    let done = false;
    try {
        const wait = channel.writer.wait(ticket);
        if (wait !== null) await move(wait);
        const socket = channel.transport();
        const secure = channel.tls();
        started = true;
        if (secure === null) await writeTo(socket, move(bytes));
        else await writeSecure(move(secure), move(bytes));
        done = true;
    } finally {
        channel.writer.leave(ticket);
        if (started && !done) channel.abort();
    }
}

async function close(channel: owned<Channel>): Task<void> {
    if (channel.closed.value.load()) return;
    const ticket = channel.writer.join();
    try {
        const wait = channel.writer.wait(ticket);
        if (wait !== null) await move(wait);
        if (channel.closed.value.load()) return;
        const secure = channel.tls();
        if (secure !== null) await closeSecure(move(secure));
    } finally {
        channel.writer.leave(ticket);
        channel.abort();
    }
}

export class Connection implements Copyable {
    private readonly channel: Channel;

    constructor() { this.channel = new Channel(); }

    connect(host: string, port: uint16, tls: TlsOptions | null): Task<void> {
        return open(copy(this.channel), host, port, copy(tls));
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
    write(data: owned<uint8[]>): Task<void> { return write(copy(this.channel), move(data)); }
    close(): Task<void> { return close(copy(this.channel)); }
    abort(): void { this.channel.abort(); }
    closed(): boolean { return this.channel.closed.value.load(); }
}
