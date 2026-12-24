// Owns the global functions besides those of URI components: URIs, the old escape, base64 and numbers.
import { addEscape, escapedByte, hexDigit, hexValue } from "./text/hex";
import { addUtf8 } from "./text/utf8";
import { leadSurrogate, pairedCharacter, trailSurrogate } from "./text/utf16";

function isLetterOrDigit(c: uint32): boolean {
    return (c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code);
}

// The characters that have a meaning in a URI, which encodeURI and decodeURI leave as they are.
function isReserved(c: uint32): boolean {
    return c === ";".code || c === ",".code || c === "/".code || c === "?".code || c === ":".code || c === "@".code
        || c === "&".code || c === "=".code || c === "+".code || c === "$".code || c === "#".code;
}

function isMark(c: uint32): boolean {
    return c === "-".code || c === "_".code || c === ".".code || c === "!".code || c === "~".code || c === "*".code
        || c === "'".code || c === "(".code || c === ")".code;
}

function textOf(bytes: Slice<uint8>): string {
    const text = string.fromBytes(bytes);
    if (text === null) throw new Error("URI malformed");
    return text;
}

export function encodeURI(text: string): string {
    const source = text.toBytes();
    let out: uint8[] = [];
    for (const b of source) {
        const c = uint32(b);
        if (isLetterOrDigit(c) || isMark(c) || isReserved(c)) out.add(b);
        else addEscape(out, b);
    }
    return textOf(out);
}

export function decodeURI(text: string): string {
    const source = text.toBytes();
    let out: uint8[] = [];
    let i: uint32 = 0;
    while (i < source.count) {
        if (source[i] !== 0x25) {
            out.add(source[i]);
            i += 1;
            continue;
        }
        const value = escapedByte(source, i);
        if (value < 0) throw new Error("URI malformed");
        if (value < 128 && isReserved(uint32(value))) {
            for (const b of source.slice(i, i + 3)) out.add(b);
        } else {
            out.add(uint8(value));
        }
        i += 3;
    }
    return textOf(out);
}

function addUnitEscape(out: mut<uint8[]>, unit: uint32): void {
    out.add(0x25);
    out.add(0x75);
    out.add(hexDigit(unit >> 12));
    out.add(hexDigit((unit >> 8) & 0x0F));
    out.add(hexDigit((unit >> 4) & 0x0F));
    out.add(hexDigit(unit & 0x0F));
}

export function escape(text: string): string {
    let out: uint8[] = [];
    for (const c of text) {
        if (isLetterOrDigit(c) || c === "@".code || c === "*".code || c === "_".code || c === "+".code
            || c === "-".code || c === ".".code || c === "/".code) {
            out.add(uint8(c));
        } else if (c < 256) {
            addEscape(out, uint8(c));
        } else if (c < 0x10000) {
            addUnitEscape(out, c);
        } else {
            addUnitEscape(out, leadSurrogate(c));
            addUnitEscape(out, trailSurrogate(c));
        }
    }
    return textOf(out);
}

class Unit {
    readonly value: uint32;
    readonly length: uint32;

    constructor(value: uint32, length: uint32) {
        this.value = value;
        this.length = length;
    }
}

// The unit of UTF-16 that the old escape at source[at] stands for, or null if there is none.
function unitAt(source: Slice<uint8>, at: uint32): Unit | null {
    if (source.count - at >= 6 && source[at] === 0x25 && source[at + 1] === 0x75) {
        let value: uint32 = 0;
        for (const b of source.slice(at + 2, at + 6)) {
            const digit = hexValue(uint32(b));
            if (digit < 0) return null;
            value = value * 16 + uint32(digit);
        }
        return new Unit(value, 6);
    }
    const byte = escapedByte(source, at);
    if (byte < 0) return null;
    return new Unit(uint32(byte), 3);
}

// What is no escape stays. An escape of half a surrogate pair without the other half is an error, because a text holds
// whole characters only.
export function unescape(text: string): string {
    const source = text.toBytes();
    let out: uint8[] = [];
    let i: uint32 = 0;
    while (i < source.count) {
        const unit = unitAt(source, i);
        if (unit === null) {
            out.add(source[i]);
            i += 1;
            continue;
        }
        let c = unit.value;
        i += unit.length;
        if (c >= 0xD800 && c <= 0xDFFF) {
            const next = i < source.count ? unitAt(source, i) : null;
            if (c >= 0xDC00 || next === null || next.value < 0xDC00 || next.value > 0xDFFF) {
                throw new Error("URI malformed");
            }
            c = pairedCharacter(c, next.value);
            i += next.length;
        }
        addUtf8(out, c);
    }
    return textOf(out);
}

function invalidCharacter(): Error {
    return new Error("ERR_INVALID_CHARACTER: Invalid character");
}

function base64Digit(value: uint32): uint8 {
    if (value < 26) return uint8(65 + value);
    if (value < 52) return uint8(71 + value);
    if (value < 62) return uint8(value - 4);
    return value === 62 ? 0x2B : 0x2F;
}

function base64Value(c: uint32): int32 {
    if (c >= "A".code && c <= "Z".code) return int32(c) - 65;
    if (c >= "a".code && c <= "z".code) return int32(c) - 71;
    if (c >= "0".code && c <= "9".code) return int32(c) + 4;
    if (c === "+".code) return 62;
    if (c === "/".code) return 63;
    return -1;
}

export function btoa(data: string): string {
    let bytes: uint8[] = [];
    for (const c of data) {
        if (c > 255) throw invalidCharacter();
        bytes.add(uint8(c));
    }
    let out: uint8[] = [];
    let i: uint32 = 0;
    while (i < bytes.count) {
        const rest = bytes.count - i;
        const second: uint32 = rest > 1 ? uint32(bytes[i + 1]) : 0;
        const third: uint32 = rest > 2 ? uint32(bytes[i + 2]) : 0;
        const word = (uint32(bytes[i]) << 16) | (second << 8) | third;
        out.add(base64Digit(word >> 18));
        out.add(base64Digit((word >> 12) & 63));
        out.add(rest > 1 ? base64Digit((word >> 6) & 63) : 0x3D);
        out.add(rest > 2 ? base64Digit(word & 63) : 0x3D);
        i += 3;
    }
    return textOf(out);
}

function isAsciiSpace(c: uint32): boolean {
    return c === 9 || c === 10 || c === 12 || c === 13 || c === 32;
}

// The forgiving decoding of base64 that the Infra Standard describes. The result has one character for each byte.
export function atob(data: string): string {
    let digits: uint32[] = [];
    for (const c of data) if (!isAsciiSpace(c)) digits.add(c);
    if (digits.count % 4 === 0 && digits.count > 0 && digits[digits.count - 1] === "=".code) {
        const removed = digits.pop();
        if (digits[digits.count - 1] === "=".code) {
            const second = digits.pop();
        }
    }
    if (digits.count % 4 === 1) throw invalidCharacter();
    let out: uint8[] = [];
    let word: uint32 = 0;
    let bits: uint32 = 0;
    for (const c of digits) {
        const value = base64Value(c);
        if (value < 0) throw invalidCharacter();
        word = ((word << 6) | uint32(value)) & 0xFFFF;
        bits += 6;
        if (bits >= 8) {
            bits -= 8;
            addUtf8(out, (word >> bits) & 0xFF);
        }
    }
    return textOf(out);
}

export function isNaN(value: float64): boolean {
    return value !== value;
}

export function isFinite(value: float64): boolean {
    return value - value === 0.0;
}

// White space and line ends of JavaScript, which parseFloat and parseInt skip.
function isSpace(c: uint32): boolean {
    return (c >= 9 && c <= 13) || c === 32 || c === 0xA0 || c === 0x1680 || (c >= 0x2000 && c <= 0x200A)
        || c === 0x2028 || c === 0x2029 || c === 0x202F || c === 0x205F || c === 0x3000 || c === 0xFEFF;
}

function charactersAfterSpace(text: string): uint32[] {
    let out: uint32[] = [];
    for (const c of text) if (out.count > 0 || !isSpace(c)) out.add(c);
    return move(out);
}

function isDigitAt(text: Slice<uint32>, at: uint32): boolean {
    return at < text.count && text[at] >= "0".code && text[at] <= "9".code;
}

function startsWithAt(text: Slice<uint32>, at: uint32, word: string): boolean {
    let i = at;
    for (const c of word) {
        if (i >= text.count || text[i] !== c) return false;
        i += 1;
    }
    return true;
}

// The leading decimal number of a text, taken apart: its digits as a text for float64.parse, and its power of ten,
// which decides between infinity and zero for a number that does not fit.
class Decimal {
    text: uint8[];
    magnitude: int64;
    found: boolean;
    significant: boolean;

    constructor() {
        this.text = [];
        this.magnitude = 0;
        this.found = false;
        this.significant = false;
    }
}

function readDigits(source: Slice<uint32>, at: uint32, fraction: boolean, number: mut<Decimal>): uint32 {
    let i = at;
    while (isDigitAt(source, i)) {
        const c = source[i];
        number.text.add(uint8(c));
        number.found = true;
        if (c !== "0".code) number.significant = true;
        if (!fraction && number.significant) number.magnitude += 1;
        if (fraction && !number.significant) number.magnitude -= 1;
        i += 1;
    }
    return i;
}

function readExponent(source: Slice<uint32>, at: uint32, number: mut<Decimal>): void {
    if (at >= source.count || (source[at] !== "e".code && source[at] !== "E".code)) return;
    let i = at + 1;
    let negative = false;
    if (i < source.count && (source[i] === "+".code || source[i] === "-".code)) {
        negative = source[i] === "-".code;
        i += 1;
    }
    if (!isDigitAt(source, i)) return;
    number.text.add(0x65);
    if (negative) number.text.add(0x2D);
    let value: int64 = 0;
    while (isDigitAt(source, i)) {
        number.text.add(uint8(source[i]));
        if (value < 1_000_000_000) value = value * 10 + int64(source[i] - "0".code);
        i += 1;
    }
    if (negative) number.magnitude -= value;
    else number.magnitude += value;
}

export function parseFloat(text: string): float64 | null {
    const source = charactersAfterSpace(text);
    let i: uint32 = 0;
    let sign: float64 = 1.0;
    if (source.count > 0 && (source[0] === "+".code || source[0] === "-".code)) {
        if (source[0] === "-".code) sign = -1.0;
        i = 1;
    }
    if (startsWithAt(source, i, "Infinity")) return sign / 0.0;
    let number = new Decimal();
    i = readDigits(source, i, false, number);
    if (number.text.count === 0) number.text.add(0x30);
    if (i < source.count && source[i] === ".".code && (number.found || isDigitAt(source, i + 1))) {
        if (isDigitAt(source, i + 1)) {
            number.text.add(0x2E);
            i = readDigits(source, i + 1, true, number);
        } else {
            i += 1;
        }
    }
    if (!number.found) return null;
    readExponent(source, i, number);
    const value = float64.parse(textOf(number.text));
    if (value !== null) return sign * value;
    return number.significant && number.magnitude > 0 ? sign / 0.0 : sign * 0.0;
}

function digitIn(c: uint32, radix: uint32): int32 {
    let value: int32 = -1;
    if (c >= "0".code && c <= "9".code) value = int32(c - "0".code);
    else if (c >= "a".code && c <= "z".code) value = int32(c - "a".code) + 10;
    else if (c >= "A".code && c <= "Z".code) value = int32(c - "A".code) + 10;
    return value >= 0 && uint32(value) < radix ? value : -1;
}

// The integer at the start of the text. A radix of 0 means that the text decides: 16 after 0x, else 10.
function integer(text: string, requested: uint32): int64 | null {
    const source = charactersAfterSpace(text);
    let i: uint32 = 0;
    let negative = false;
    if (source.count > 0 && (source[0] === "+".code || source[0] === "-".code)) {
        negative = source[0] === "-".code;
        i = 1;
    }
    let radix: uint32 = requested === 0 ? 10 : requested;
    const hexadecimal = startsWithAt(source, i, "0x") || startsWithAt(source, i, "0X");
    if (hexadecimal && (requested === 0 || requested === 16)) {
        radix = 16;
        i += 2;
    }
    const limit: uint64 = negative ? 9_223_372_036_854_775_808 : 9_223_372_036_854_775_807;
    let value: uint64 = 0;
    let found = false;
    while (i < source.count) {
        const digit = digitIn(source[i], radix);
        if (digit < 0) break;
        if (value > (limit - uint64(digit)) / uint64(radix)) {
            throw new Error("ERR_OUT_OF_RANGE: The number does not fit int64");
        }
        value = value * uint64(radix) + uint64(digit);
        found = true;
        i += 1;
    }
    if (!found) return null;
    return negative ? int64(0 - value) : int64(value);
}

export function parseInt(text: string): int64 | null {
    return integer(text, 0);
}

// A radix other than 0 and 2 to 36 gives null.
export function parseInt(text: string, radix: int32): int64 | null {
    if (radix !== 0 && (radix < 2 || radix > 36)) return null;
    return integer(text, uint32(radix));
}
