import { setTimeout, setInterval, Timer } from "js:globals";

declare function sleep(ms: uint32): Task<void>;

class Current {
    timer: Timer | null;
    constructor() { this.timer = null; }
}

function largeTimeout(): Timer {
    const timer = setTimeout(move((): void => {
        throw new Error("large fired");
    }), 4294967295);
    const other = timer;
    other.unref();
    if (timer.hasRef()) throw new Error("still ref");
    other.ref();
    if (!timer.hasRef()) throw new Error("not ref");
    timer.refresh();
    return timer;
}

async function zeroTimeout(): Task<void> {
    const calls = new Shared<Atomic<uint32>>(new Atomic<uint32>(0));
    const mark = copy(calls);
    const timer = setTimeout(move((): void => {
        mark.value.store(mark.value.load() + 1);
    }), 0);
    if (calls.value.load() !== 0) throw new Error("early call");
    await sleep(10);
    if (calls.value.load() !== 1) throw new Error("bad count");
    if (timer.hasRef()) throw new Error("ref left");
    if (timer.cancelled()) throw new Error("cancelled");
    timer.refresh();
    await sleep(10);
    if (calls.value.load() !== 1) throw new Error("refired");
}

async function intervalCancel(): Task<void> {
    const calls = new Shared<Atomic<uint32>>(new Atomic<uint32>(0));
    const mark = copy(calls);
    const current = new Shared<Mutex<Current>>(new Mutex<Current>(new Current()));
    const self = copy(current);
    const timer = setInterval(move((): void => {
        {
            using lock = self.value.lock();
            const active = lock.value.timer;
            if (active === null) throw new Error("not scheduled");
            active.cancel();
            active.cancel();
        }
        mark.value.store(mark.value.load() + 1);
    }), 1);
    {
        using lock = current.value.lock();
        lock.value.timer = timer;
    }
    await sleep(10);
    if (calls.value.load() !== 1) throw new Error("bad count");
    {
        using lock = current.value.lock();
        const active = lock.value.timer;
        if (active === null) throw new Error("not scheduled");
        if (!active.cancelled()) throw new Error("not cancelled");
    }
}

export async function main(): Task<void> {
    const timer = largeTimeout();
    await sleep(10);
    timer.cancel();
    if (!timer.cancelled()) throw new Error("not cancelled");
    if (timer.hasRef()) throw new Error("still ref");
    timer.cancel();
    timer.refresh();
    if (!timer.cancelled()) throw new Error("revived");
    if (timer.hasRef()) throw new Error("ref after cancel");
    await zeroTimeout();
    await intervalCancel();
}
