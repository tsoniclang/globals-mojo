import { Waiters, NativeSignal, nativeSignal, nativeWake } from "../streams/wait";

class Ticket {
    readonly number: uint64;
    readonly ready: Waiters;

    constructor(number: uint64) {
        this.number = number;
        this.ready = new Waiters();
    }
}

class Queue {
    next: uint64;
    items: Ticket[];

    constructor() {
        this.next = 0;
        this.items = [];
    }
}

export class Turns implements Copyable {
    private readonly queue: Shared<Mutex<Queue>>;

    constructor() {
        this.queue = new Shared<Mutex<Queue>>(new Mutex<Queue>(new Queue()));
    }

    join(): uint64 {
        using guard = this.queue.value.lock();
        const id = guard.value.next;
        guard.value.next += 1;
        guard.value.items.add(new Ticket(id));
        return id;
    }

    wait(id: uint64): Task<void> | null {
        using guard = this.queue.value.lock();
        if (guard.value.items[0].number === id) return null;
        let i: uint32 = 1;
        while (i < guard.value.items.count) {
            if (guard.value.items[i].number === id) return guard.value.items[i].ready.next();
            i += 1;
        }
        throw new Error("ERR_INVALID_STATE: Unknown operation");
    }

    leave(id: uint64): void {
        using guard = this.queue.value.lock();
        let i: uint32 = 0;
        while (i < guard.value.items.count) {
            if (guard.value.items[i].number === id) {
                guard.value.items.remove(i);
                if (i === 0 && guard.value.items.count > 0) guard.value.items[0].ready.wake();
                return;
            }
            i += 1;
        }
    }
}

async function signal<T>(work: owned<Task<T>>, changed: NativeSignal): Task<T> {
    try {
        return await move(work);
    } finally {
        nativeWake(changed);
    }
}

export async function interruptible<T>(
    work: owned<Task<T>>, abort: owned<Waiters>, closed: owned<Shared<Atomic<boolean>>>
): Task<T> {
    if (closed.value.load()) throw new Error("ABORT_ERR: Connection aborted");
    const done = nativeSignal();
    const wait = abort.next(done);
    const observed = signal<T>(move(work), done);
    await move(wait);
    if (closed.value.load()) throw new Error("ABORT_ERR: Connection aborted");
    return await move(observed);
}
