// Owns performance and its entries. The timeline of a thread is kept by the native file.
declare function nativeNow(): float64;
declare function nativeTimeOrigin(): float64;
declare function nativeRecord(name: string, entryType: string, startTime: float64, duration: float64): void;
declare function nativeCount(): uint32;
declare function nativeName(index: uint32): string;
declare function nativeType(index: uint32): string;
declare function nativeStart(index: uint32): float64;
declare function nativeDuration(index: uint32): float64;
declare function nativeClear(entryType: string, name: owned<string | null>): void;

export class PerformanceEntry implements ImplicitlyCopyable {
    readonly name: string;
    readonly entryType: string;
    readonly startTime: float64;
    readonly duration: float64;

    constructor(name: string, entryType: string, startTime: float64, duration: float64) {
        this.name = name;
        this.entryType = entryType;
        this.startTime = startTime;
        this.duration = duration;
    }
}

export class PerformanceMarkOptions {
    startTime: float64 | null;
    detail: string | null;

    constructor() {
        this.startTime = null;
        this.detail = null;
    }
}

export class PerformanceMeasureOptions {
    start: float64 | null;
    end: float64 | null;
    duration: float64 | null;
    detail: string | null;

    constructor() {
        this.start = null;
        this.end = null;
        this.duration = null;
        this.detail = null;
    }
}

function invalidArgument(text: string): Error {
    return new Error("ERR_INVALID_ARG_VALUE: " + text);
}

// The time of the last mark with this name.
function markTime(name: string): float64 {
    let i = nativeCount();
    while (i > 0) {
        i -= 1;
        if (nativeType(i) === "mark" && nativeName(i) === name) return nativeStart(i);
    }
    throw invalidArgument(`The "${name}" performance mark has not been set`);
}

function record(name: string, entryType: string, startTime: float64, duration: float64): PerformanceEntry {
    nativeRecord(name, entryType, startTime, duration);
    return new PerformanceEntry(name, entryType, startTime, duration);
}

function measured(name: string, start: float64, end: float64): PerformanceEntry {
    return record(name, "measure", start, end - start);
}

// The entries of the timeline that have this type and name; null stands for every one.
function entries(entryType: string | null, name: string | null): PerformanceEntry[] {
    let out: PerformanceEntry[] = [];
    const count = nativeCount();
    for (let i: uint32 = 0; i < count; i += 1) {
        const type = nativeType(i);
        if (entryType !== null && entryType !== type) continue;
        const entryName = nativeName(i);
        if (name !== null && name !== entryName) continue;
        const entry = new PerformanceEntry(entryName, type, nativeStart(i), nativeDuration(i));
        let at = out.count;
        out.add(entry);
        while (at > 0 && out[at - 1].startTime > entry.startTime) {
            out[at] = out[at - 1];
            at -= 1;
        }
        out[at] = entry;
    }
    return move(out);
}

export class performance {
    private constructor() {}

    static now(): float64 {
        return nativeNow();
    }

    static timeOrigin(): float64 {
        return nativeTimeOrigin();
    }

    static mark(name: string): PerformanceEntry {
        return record(name, "mark", nativeNow(), 0.0);
    }

    static mark(name: string, options: PerformanceMarkOptions): PerformanceEntry {
        const start = options.startTime ?? nativeNow();
        if (!(start >= 0.0)) throw invalidArgument("The start time of a mark cannot be negative");
        return record(name, "mark", start, 0.0);
    }

    static measure(name: string): PerformanceEntry {
        return measured(name, 0.0, nativeNow());
    }

    static measure(name: string, start: string, end: string): PerformanceEntry {
        return measured(name, markTime(start), markTime(end));
    }

    static measure(name: string, options: PerformanceMeasureOptions): PerformanceEntry {
        const duration = options.duration;
        const start = options.start;
        const end = options.end;
        if (duration === null) return measured(name, start ?? 0.0, end ?? nativeNow());
        if (start !== null && end !== null) throw invalidArgument("A measure takes at most two of start, end and duration");
        if (!(duration >= 0.0)) throw invalidArgument("The duration of a measure cannot be negative");
        if (end !== null) return measured(name, end - duration, end);
        if (start === null) return measured(name, 0.0, nativeNow());
        return measured(name, start, start + duration);
    }

    static clearMarks(): void {
        nativeClear("mark", null);
    }

    static clearMarks(name: string): void {
        nativeClear("mark", name);
    }

    static clearMeasures(): void {
        nativeClear("measure", null);
    }

    static clearMeasures(name: string): void {
        nativeClear("measure", name);
    }

    static getEntries(): PerformanceEntry[] {
        return entries(null, null);
    }

    static getEntriesByType(type: string): PerformanceEntry[] {
        return entries(type, null);
    }

    static getEntriesByName(name: string): PerformanceEntry[] {
        return entries(null, name);
    }

    static getEntriesByName(name: string, type: string): PerformanceEntry[] {
        return entries(type, name);
    }
}
