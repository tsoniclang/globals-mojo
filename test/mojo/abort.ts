import { AbortController, AbortSignal, EventSubscription } from "js:globals";

function retainInner(a: AbortSignal, b: AbortSignal): AbortSignal {
    const inner = AbortSignal.any([copy(a), copy(b)]);
    return AbortSignal.any([move(inner)]);
}

function nested(): void {
    let origin = new AbortController();
    let other = new AbortController();
    const result = retainInner(origin.signal, other.signal);
    origin.abort("via linked signal");
    if ((result.reason() ?? "") !== "via linked signal") throw new Error("nested");
}

class Current {
    token: EventSubscription | null;
    constructor() { this.token = null; }
}
export function main(): void {
    nested();
    let controller = new AbortController();
    let signal = copy(controller.signal);
    const state = new Shared<Mutex<Current>>(new Mutex<Current>(new Current()));
    const target = copy(state);
    signal.onAbort(move((): void => {
        using lock = target.value.lock();
        if (lock.value.token !== null) lock.value.token.close();
    }));
    const link = signal.onAbort((): void => { throw new Error("listener after close"); });
    {
        using lock = state.value.lock();
        lock.value.token = move(link);
    }
    controller.abort("first");
    controller.abort("second");
    if ((signal.reason() ?? "") !== "first") throw new Error("wrong first reason");
}
