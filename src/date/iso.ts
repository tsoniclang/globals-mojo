// ISO 8601 parsing and writing for Date.

import { inRange, localMilliseconds, Moment, momentOf } from "./calendar";

function isDigit(code: uint32 | null): boolean {
    return code !== null && code >= "0".code && code <= "9".code;
}

function digitValue(code: uint32): int32 {
    return int32(code - "0".code);
}

class Place {
    readonly text: string;
    pos: Position;

    constructor(text: string, pos: Position) {
        this.text = text;
        this.pos = pos;
    }

    peek(): uint32 | null {
        return this.pos.code;
    }

    atEnd(): boolean {
        return this.pos === this.text.end;
    }

    advance(this: mut<Place>): void {
        const next = this.pos.next();
        if (next !== null) this.pos = next;
    }

    consume(this: mut<Place>, ch: string): boolean {
        const next = this.pos.after(ch);
        if (next === null) return false;
        this.pos = next;
        return true;
    }

    readDigits(this: mut<Place>, count: uint32): string | null {
        let out = "";
        for (let i: uint32 = 0; i < count; i += 1) {
            const c = this.pos.code;
            if (!isDigit(c)) return null;
            const next = this.pos.next();
            if (next === null) return null;
            out += this.text.slice(this.pos, next);
            this.pos = next;
        }
        return out;
    }
}

function readUnsigned(place: mut<Place>, count: uint32): int32 | null {
    const text = place.readDigits(count);
    if (text === null) return null;
    return int32.parse(text);
}

function readYear(place: mut<Place>): int32 | null {
    let negative = false;
    let count: uint32 = 4;
    if (place.consume("+")) {
        count = 6;
    } else if (place.consume("-")) {
        negative = true;
        count = 6;
    }
    const text = place.readDigits(count);
    if (text === null) return null;
    const value = int32.parse(text);
    if (value === null) return null;
    if (negative && value === 0) return null;
    if (negative) return -value;
    return value;
}

function readFraction(place: mut<Place>): int32 | null {
    let count: uint32 = 0;
    let milliseconds: int32 = 0;
    while (true) {
        const c = place.peek();
        if (c === null) break;
        if (c < "0".code || c > "9".code) break;
        if (count === 9) return null;
        if (count < 3) milliseconds = milliseconds * 10 + digitValue(c);
        place.advance();
        count += 1;
    }
    if (count === 0) return null;
    while (count < 3) {
        milliseconds *= 10;
        count += 1;
    }
    return milliseconds;
}

function readZone(place: mut<Place>): int64 | null {
    if (place.consume("Z")) return 0;
    let sign: int64 = 1;
    if (place.consume("+")) {
        sign = 1;
    } else if (place.consume("-")) {
        sign = -1;
    } else {
        return null;
    }
    const hours = readUnsigned(place, 2);
    if (hours === null || hours > 23) return null;
    if (!place.consume(":")) return null;
    const minutes = readUnsigned(place, 2);
    if (minutes === null || minutes > 59) return null;
    return sign * (int64(hours) * 60 + int64(minutes));
}

function finish(moment: Moment, offsetMinutes: int64): int64 | null {
    const local = localMilliseconds(moment);
    if (local === null) return null;
    const total = local - offsetMinutes * 60_000;
    return inRange(total) ? total : null;
}

function finishDate(year: int32, month: int32, day: int32): int64 | null {
    return finish(new Moment(year, month, day, 0, 0, 0, 0), 0);
}

export function parse(text: string): int64 | null {
    let place = new Place(text, text.start);
    const year = readYear(place);
    if (year === null) return null;
    if (!place.consume("-")) return null;
    const month = readUnsigned(place, 2);
    if (month === null) return null;
    if (!place.consume("-")) return null;
    const day = readUnsigned(place, 2);
    if (day === null) return null;
    if (place.atEnd()) return finishDate(year, month, day);
    if (!place.consume("T")) return null;
    const hours = readUnsigned(place, 2);
    if (hours === null) return null;
    if (!place.consume(":")) return null;
    const minutes = readUnsigned(place, 2);
    if (minutes === null) return null;
    let seconds = 0;
    let milliseconds = 0;
    if (place.consume(":")) {
        const value = readUnsigned(place, 2);
        if (value === null) return null;
        seconds = value;
        if (place.consume(".")) {
            const fraction = readFraction(place);
            if (fraction === null) return null;
            milliseconds = fraction;
        }
    }
    const zone = readZone(place);
    if (zone === null) return null;
    if (!place.atEnd()) return null;
    return finish(new Moment(year, month, day, hours, minutes, seconds, milliseconds), zone);
}

function padded(value: int32, width: uint32): string {
    let text = `${value}`;
    while (text.characterCount < width) text = "0" + text;
    return text;
}

function yearText(year: int32): string {
    if (year >= 0 && year <= 9999) return padded(year, 4);
    if (year < 0) return "-" + padded(-year, 6);
    return "+" + padded(year, 6);
}

export function write(milliseconds: int64): string {
    const m = momentOf(milliseconds);
    return `${yearText(m.year)}-${padded(m.month, 2)}-${padded(m.day, 2)}` +
        `T${padded(m.hours, 2)}:${padded(m.minutes, 2)}:` +
        `${padded(m.seconds, 2)}.${padded(m.milliseconds, 3)}Z`;
}
