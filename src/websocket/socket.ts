import { Connection } from "../network/connection";
import { within } from "../network/turns";
import { Timer } from "../timers";
import { Waiters } from "../streams/wait";
import { reportError } from "../subscriptions/report";
import { Decoder, masked, closeBytes } from "./frames";
import { Destination, handshake } from "./transport";
import { Listeners, WebSocketCloseEvent, WebSocketMessage } from "./events";
import { launch } from "./lifetime";

class Out {
    readonly data: uint8[];
    readonly size: int64;
    readonly last: boolean;

    constructor(opcode: uint8, payload: Slice<uint8>) {
        this.data = masked(opcode, payload);
        this.size = opcode < 8 ? int64(payload.count) : 0;
        this.last = opcode === 8;
    }
}

class State {
    phase: uint8;
    protocol: string;
    queued: int64;
    frames: (Out | null)[];
    cursor: uint32;
    owner: Timer | null;
    received: boolean;

    constructor() {
        this.phase = 0;
        this.protocol = "";
        this.queued = 0;
        this.frames = [];
        this.cursor = 0;
        this.owner = null;
        this.received = false;
    }
}

export class Socket implements Copyable {
    readonly connection: Connection;
    readonly opened: Listeners<boolean>;
    readonly messages: Listeners<WebSocketMessage>;
    readonly errors: Listeners<string>;
    readonly closes: Listeners<WebSocketCloseEvent>;
    readonly output: Waiters;
    readonly answer: Waiters;
    private readonly state: Shared<Mutex<State>>;

    constructor() {
        this.connection = new Connection();
        this.opened = new Listeners<boolean>();
        this.messages = new Listeners<WebSocketMessage>();
        this.errors = new Listeners<string>();
        this.closes = new Listeners<WebSocketCloseEvent>();
        this.output = new Waiters();
        this.answer = new Waiters();
        this.state = new Shared<Mutex<State>>(new Mutex<State>(new State()));
    }

    begin(site: owned<Destination>): void {
        const activity = new Activity(this, move(site));
        const owner = new Timer(launch(move((): void => { activity.start(); })));
        using guard = this.state.value.lock();
        guard.value.owner = owner;
    }

    phase(): uint8 {
        using guard = this.state.value.lock();
        return guard.value.phase;
    }

    protocol(): string {
        using guard = this.state.value.lock();
        return guard.value.protocol;
    }

    buffered(): int64 {
        using guard = this.state.value.lock();
        return guard.value.queued;
    }

    open(protocol: string): void {
        using guard = this.state.value.lock();
        if (guard.value.phase !== 0) throw new Error("WebSocket closed during connection");
        guard.value.protocol = protocol;
        guard.value.phase = 1;
    }

    private enqueue(frame: owned<Out>): void {
        using guard = this.state.value.lock();
        guard.value.queued += frame.size;
        if (frame.last) guard.value.phase = 2;
        guard.value.frames.add(move(frame));
        this.output.wake();
    }

    send(opcode: uint8, data: Slice<uint8>): void {
        const phase = this.phase();
        if (phase === 0) throw new Error("ERR_INVALID_STATE: WebSocket is not open");
        if (phase === 1) this.enqueue(new Out(opcode, data));
    }

    close(code: int32, reason: string): void {
        const phase = this.phase();
        if (phase >= 2) return;
        if (phase === 0) {
            {
                using guard = this.state.value.lock();
                guard.value.phase = 2;
            }
            this.connection.abort();
        } else this.enqueue(new Out(8, closeBytes(code, reason)));
    }

    take(): Out | null {
        using guard = this.state.value.lock();
        if (guard.value.frames.count === 0) return null;
        const i = guard.value.cursor;
        const next = replace(guard.value.frames[i], null);
        guard.value.cursor += 1;
        if (guard.value.cursor === guard.value.frames.count) {
            guard.value.frames = [];
            guard.value.cursor = 0;
        }
        return move(next);
    }

    wrote(count: int64): void {
        using guard = this.state.value.lock();
        guard.value.queued -= count;
    }

    responded(): boolean {
        using guard = this.state.value.lock();
        return guard.value.received;
    }

    acknowledge(): void {
        using guard = this.state.value.lock();
        guard.value.received = true;
        this.answer.wake();
    }

    private stop(): void {
        using guard = this.state.value.lock();
        guard.value.phase = 3;
        guard.value.frames = [];
        guard.value.queued = 0;
        const owner = guard.value.owner;
        if (owner !== null) owner.cancel();
    }

    detach(): void {
        this.stop();
        this.connection.abort();
        this.opened.end();
        this.messages.end();
        this.errors.end();
    }

    finish(event: WebSocketCloseEvent, failure: string | null): void {
        if (failure !== null) this.errors.emit(failure, false);
        this.detach();
        this.closes.emit(event, true);
        this.closes.end();
    }
}

async function write(socket: owned<Socket>): Task<void> {
    try {
        while (true) {
            const frame = socket.take();
            if (frame === null) {
                await socket.output.next();
                continue;
            }
            const { data, size, last } = move(frame);
            await socket.connection.write(move(data));
            socket.wrote(size);
            if (!last) continue;
            if (!socket.responded() && !(await within(socket.answer.next(), 5000))) {
                await socket.connection.close();
            }
            return;
        }
    } catch (error) {
        socket.connection.abort();
        throw move(error);
    }
}

async function receive(socket: owned<Socket>, first: owned<uint8[]>): Task<WebSocketCloseEvent> {
    let decoder = new Decoder(move(first));
    while (true) {
        try {
            const item = decoder.next();
            if (item !== null) {
                if (item.opcode === 8) {
                    socket.close(item.code, item.text);
                    return new WebSocketCloseEvent(item.code, item.text, true);
                }
                if (item.opcode === 9) socket.send(10, item.bytes);
                if (socket.phase() === 1) {
                    if (item.opcode === 1) socket.messages.emit(new WebSocketMessage(item.text), false);
                    if (item.opcode === 2) socket.messages.emit(new WebSocketMessage(item.bytes), false);
                }
                continue;
            }
        } catch (error) {
            socket.close(decoder.failure, "");
            return new WebSocketCloseEvent(1006, "", false);
        }
        const bytes = await socket.connection.read(65536);
        if (bytes === null) throw new Error("WebSocket ended without a close frame");
        decoder.put(move(bytes));
    }
}

async function run(socket: owned<Socket>, site: owned<Shared<Destination>>): Task<void> {
    try {
        if (socket.phase() !== 0) throw new Error("WebSocket closed during connection");
        const opening = await handshake(copy(socket.connection), move(site));
        const { protocol, first } = move(opening);
        socket.open(protocol);
        socket.opened.emit(true, true);
        socket.opened.end();
        const writer = write(copy(socket));
        const event = await receive(copy(socket), move(first));
        socket.acknowledge();
        await move(writer);
        await socket.connection.close();
        socket.finish(event, event.wasClean ? null : "Invalid WebSocket frame");
    } catch (error) {
        socket.finish(new WebSocketCloseEvent(1006, "", false), error.message);
    }
}

class Activity {
    readonly socket: Socket;
    readonly target: Shared<Destination>;
    readonly job: Shared<Mutex<Task<void> | null>>;

    constructor(socket: Socket, site: owned<Destination>) {
        this.socket = copy(socket);
        this.target = new Shared<Destination>(move(site));
        this.job = new Shared<Mutex<Task<void> | null>>(new Mutex<Task<void> | null>(null));
    }

    start(): void {
        const task = run(copy(this.socket), copy(this.target));
        using guard = this.job.value.lock();
        guard.value = move(task);
    }

    @drop
    release(this: mut<Activity>): void {
        try {
            this.socket.detach();
            this.socket.closes.end();
        } catch (error) { reportError(move(error)); }
    }
}
