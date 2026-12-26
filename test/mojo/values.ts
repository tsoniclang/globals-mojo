import { Duration, DurationFormat, DurationFormatOptions, NumberFormat } from "js:intl";
import { Date, Math, parseFloat, parseInt, TextEncoder, URLSearchParams } from "js:globals";

function checkInstant(ms: int64): void {
    const date = new Date(ms);
    const text = date.toISOString();
    const parsed = Date.parse(text);
    if (parsed === null || parsed !== ms) throw new Error(text);
    if (date.getTime() !== ms) throw new Error("milliseconds");
    date.getFullYear();
    date.toString();
}

function invalidInstant(ms: int64): void {
    try { new Date(ms); }
    catch (error) {
        if (error.message.startsWith("ERR_OUT_OF_RANGE:")) return;
        throw move(error);
    }
    throw new Error("accepted instant outside whole days");
}

function calendar(): void {
    checkInstant(-9_223_372_036_742_400_000);
    checkInstant(9_223_372_036_742_399_999);
    invalidInstant(-9_223_372_036_742_400_001);
    invalidInstant(9_223_372_036_742_400_000);
    checkInstant(9_007_199_254_740_993);
    checkInstant(-9_007_199_254_740_993);
    const future = Date.UTC(1000000, 0, 1, 0, 0, 0, 0);
    if (future === null || new Date(future).toISOString() !== "+1000000-01-01T00:00:00.000Z") throw new Error("year");
    if (Date.parse("+999999999-01-01") !== null) throw new Error("day overflow");
}

function numbers(): void {
    if (Math.round(2.5) !== 3.0) throw new Error("round");
    if (Math.min(1.0, Math.sqrt(-1.0)) !== 1.0) throw new Error("min");
    if (parseInt("12px") !== null || parseFloat("1.5meters") !== null) throw new Error("suffix");
    if (parseInt("9223372036854775808") !== null || parseInt("-9223372036854775809") !== null) throw new Error("overflow");
    if ((parseInt("9007199254740993") ?? 0) !== 9007199254740993) throw new Error("precision");
}

function text(): void {
    const encoder = new TextEncoder();
    let bytes: uint8[] = [0, 0, 0, 0, 0];
    const encoded = encoder.encodeInto("A€😀", bytes);
    if (encoded.read !== 4 || encoded.written !== 4) throw new Error("UTF-8 count");
    let params = new URLSearchParams("😀=a&\uE000=b&😀=c");
    params.sort();
    const sorted = params.values();
    if (sorted.count !== 3 || sorted[0] !== "b" || sorted[1] !== "a" || sorted[2] !== "c") throw new Error("UTF-8 order");
}

function durations(): void {
    const format = new DurationFormat("en-US");
    let largest = new Duration();
    largest.years = 9223372036854775807;
    let digits = "";
    for (const part of format.formatToParts(largest)) {
        if (part.type === "integer") digits += part.value;
    }
    if (digits !== "9223372036854775807") throw new Error("largest duration component");

    let options = new DurationFormatOptions();
    options.style = "digital";
    let earliest = new Duration();
    const negative: int64 = -9223372036854775807;
    earliest.seconds = negative - 1;
    earliest.milliseconds = -1001;
    const combined = new DurationFormat("en-US", options).format(earliest);
    if (combined !== "-0:00:9223372036854775809.001") throw new Error("duration carry " + combined);
    const value = Math.sqrt(-1.0);
    const numbers = new NumberFormat("en-US");
    let parts = "";
    for (const part of numbers.formatToParts(value)) {
        if (part.value === "-" && part.type !== "minusSign") throw new Error("NaN sign");
        if (part.value === "NaN" && part.type !== "nan") throw new Error("NaN type");
        parts += part.value;
    }
    if (parts !== numbers.format(value)) throw new Error("NaN formatting");
}

export function main(): void {
    durations();
    numbers();
    text();
    calendar();
}
