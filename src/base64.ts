import { addUtf8 } from "./text/utf8";

function textOf(bytes: Slice<uint8>): string {
    const text = string.fromBytes(bytes);
    if (text === null) throw invalidCharacter();
    return text;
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
