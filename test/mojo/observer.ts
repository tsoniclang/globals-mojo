import { performance, PerformanceMarkOptions, PerformanceObserver, PerformanceObserverEntryList, PerformanceObserverInit, ReadableStream, ReadableStreamSource, ReadableStreamDefaultController } from "js:globals";

function watch(done: ReadableStreamDefaultController): PerformanceObserver {
    const finish = copy(done);
    let initial = new PerformanceMarkOptions();
    initial.startTime = 4.0;
    performance.mark("m4", initial);
    initial.startTime = 1.0;
    performance.mark("m1a", initial);
    performance.mark("m1b", initial);
    const captured = new Shared<Atomic<int32>>(new Atomic<int32>(0));
    let observer = new PerformanceObserver(move((list: PerformanceObserverEntryList): void => {
        const entries = list.getEntriesByType("mark");
        const phase = captured.value.load();
        if (phase === 0) {
            if (entries.count !== 3) throw new Error("buffered count");
            if (entries[0].name !== "m1a" || entries[1].name !== "m1b" || entries[2].name !== "m4") {
                throw new Error("buffered order");
            }
            if (entries[0].startTime !== 1.0 || entries[1].startTime !== 1.0 || entries[2].startTime !== 4.0) {
                throw new Error("buffered start time");
            }
            let later = new PerformanceMarkOptions();
            later.startTime = 2.0;
            performance.mark("fourth", later);
            captured.value.store(1);
            return;
        }
        if (phase !== 1) throw new Error("extra callback");
        if (entries.count !== 1) throw new Error("separate delivery");
        if (entries[0].name !== "fourth" || entries[0].startTime !== 2.0) throw new Error("fourth order");
        captured.value.store(2);
        finish.close();
    }));
    let init = new PerformanceObserverInit();
    init.type = "mark";
    init.buffered = true;
    observer.observe(init);
    return move(observer);
}

export async function main(): Task<void> {
    const owner = new Shared<Mutex<PerformanceObserver | null>>(new Mutex<PerformanceObserver | null>(null));
    const hold = copy(owner);
    let source = new ReadableStreamSource();
    source.start = move(async (controller: ReadableStreamDefaultController): Task<void> => {
        const observer = watch(controller);
        using guard = hold.value.lock();
        guard.value = move(observer);
    });
    const stream = new ReadableStream(move(source));
    const reader = stream.getReader();
    const result = await reader.read();
    if (!result.done) throw new Error("unexpected data");
    reader.releaseLock();
}
