import { console, performance, PerformanceObserver, PerformanceObserverEntryList, PerformanceObserverInit, ReadableStream } from "js:globals";

export async function main(): Task<void> {
    let first = new PerformanceObserver(move((entries: PerformanceObserverEntryList): void => {
        console.log("first");
        throw new Error("observer failure");
    }));
    let next = new PerformanceObserver(move((entries: PerformanceObserverEntryList): void => {
        console.log("second");
    }));
    let options = new PerformanceObserverInit();
    options.type = "mark";
    first.observe(options);
    next.observe(options);
    performance.mark("go");
    const stream = new ReadableStream();
    const reader = stream.getReader();
    await reader.read();
    throw new Error("missing observer error");
}
