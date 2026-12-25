import { TextDecoder, TextDecoderOptions, TextDecodeOptions } from "js:globals";

function expect(condition: boolean, message: string): void {
    if (!condition) {
        throw new Error(message);
    }
}

function decoder(label: string, fatal: boolean, ignoreBOM: boolean): TextDecoder {
    let opts = new TextDecoderOptions();
    opts.fatal = fatal;
    opts.ignoreBOM = ignoreBOM;
    return new TextDecoder(label, opts);
}

function streamText(input: uint8[], cut: uint32, label: string, fatal: boolean, ignoreBOM: boolean): string {
    let d = decoder(label, fatal, ignoreBOM);
    let streaming = new TextDecodeOptions();
    streaming.stream = true;
    return d.decode(input.slice(0, cut), streaming) + d.decode(input.slice(cut));
}

function validAll(input: uint8[], expected: string, label: string, ignoreBOM: boolean): void {
    let i: uint32 = 0;
    while (i <= input.count) {
        expect(streamText(input, i, label, true, ignoreBOM) === expected, "valid split " + label);
        expect(streamText(input, i, label, false, ignoreBOM) === expected, "valid split " + label);
        i = i + 1;
    }
}

function ascii(label: string): uint8[] {
    if (label === "utf-16le") {
        return [0x41, 0x00];
    }
    if (label === "utf-16be") {
        return [0x00, 0x41];
    }
    return [0x41];
}

function fatalSplit(input: uint8[], cut: uint32, label: string, ignoreBOM: boolean): void {
    let d = decoder(label, true, ignoreBOM);
    let streaming = new TextDecodeOptions();
    streaming.stream = true;
    let msg = "";
    try {
        d.decode(input.slice(0, cut), streaming);
        d.decode(input.slice(cut));
    } catch (error) {
        msg = error.message;
    }
    expect(msg.startsWith("ERR_ENCODING_INVALID"), "fatal invalid " + label);
    expect(d.decode(ascii(label)) === "A", "reset " + label);
}

function invalidAll(input: uint8[], expected: string, label: string, ignoreBOM: boolean): void {
    let i: uint32 = 0;
    while (i <= input.count) {
        expect(streamText(input, i, label, false, ignoreBOM) === expected, "replacement split " + label);
        fatalSplit(input, i, label, ignoreBOM);
        i = i + 1;
    }
}

function flush(label: string, tail: uint8[], fatal: boolean): void {
    let d = decoder(label, fatal, false);
    let streaming = new TextDecodeOptions();
    streaming.stream = true;
    expect(d.decode(tail, streaming) === "", "pending tail");
    if (fatal) {
        let msg = "";
        try {
            d.decode();
        } catch (error) {
            msg = error.message;
        }
        expect(msg.startsWith("ERR_ENCODING_INVALID"), "noarg fatal");
        expect(d.decode(ascii(label)) === "A", "flush reset");
    } else {
        expect(d.decode() === "\uFFFD", "noarg replacement");
    }
}

function valid(): void {
    validAll([0x41], "A", "utf-8", false);
    validAll([0xE2, 0x82, 0xAC], "\u20AC", "utf-8", false);
    validAll([0xF0, 0x9F, 0x98, 0x80], "😀", "utf-8", false);
    validAll([0xEF, 0xBB, 0xBF, 0x41], "A", "utf-8", false);
    validAll([0xEF, 0xBB, 0xBF, 0x41], "\uFEFFA", "utf-8", true);
    validAll([0x41, 0x00], "A", "utf-16le", false);
    validAll([0xAC, 0x20], "\u20AC", "utf-16le", false);
    validAll([0x3D, 0xD8, 0x00, 0xDE], "😀", "utf-16le", false);
    validAll([0xFF, 0xFE, 0x41, 0x00], "A", "utf-16le", false);
    validAll([0xFF, 0xFE, 0x41, 0x00], "\uFEFFA", "utf-16le", true);
    validAll([0x00, 0x41], "A", "utf-16be", false);
    validAll([0x20, 0xAC], "\u20AC", "utf-16be", false);
    validAll([0xD8, 0x3D, 0xDE, 0x00], "😀", "utf-16be", false);
    validAll([0xFE, 0xFF, 0x00, 0x41], "A", "utf-16be", false);
    validAll([0xFE, 0xFF, 0x00, 0x41], "\uFEFFA", "utf-16be", true);
    validAll([0x41], "A", "windows-1252", false);
    validAll([0x80], "\u20AC", "windows-1252", false);
    validAll([0x41, 0x80, 0x42], "A\u20ACB", "windows-1252", false);
    validAll([0xEF, 0xBB, 0xBF], "\u00EF\u00BB\u00BF", "windows-1252", false);
}

function invalid(): void {
    invalidAll([0xFF], "\uFFFD", "utf-8", false);
    invalidAll([0xFF, 0x41], "\uFFFDA", "utf-8", false);
    invalidAll([0x41, 0xFF], "A\uFFFD", "utf-8", false);
    invalidAll([0x41, 0xFF, 0x42], "A\uFFFDB", "utf-8", false);
    invalidAll([0xF0], "\uFFFD", "utf-8", false);
    invalidAll([0xF0, 0x9F], "\uFFFD", "utf-8", false);
    invalidAll([0xF0, 0x9F, 0x98], "\uFFFD", "utf-8", false);
    invalidAll([0x41, 0xF0, 0x9F], "A\uFFFD", "utf-8", false);
    invalidAll([0xE2], "\uFFFD", "utf-8", false);
    invalidAll([0xE2, 0x82], "\uFFFD", "utf-8", false);
    invalidAll([0x3D, 0xD8], "\uFFFD", "utf-16le", false);
    invalidAll([0x3D, 0xD8, 0x41, 0x00], "\uFFFDA", "utf-16le", false);
    invalidAll([0x41, 0x00, 0x3D, 0xD8], "A\uFFFD", "utf-16le", false);
    invalidAll([0x41, 0x00, 0x3D, 0xD8, 0x42, 0x00], "A\uFFFDB", "utf-16le", false);
    invalidAll([0xAC], "\uFFFD", "utf-16le", false);
    invalidAll([0x41, 0x00, 0xAC], "A\uFFFD", "utf-16le", false);
    invalidAll([0xD8, 0x3D], "\uFFFD", "utf-16be", false);
    invalidAll([0xD8, 0x3D, 0x00, 0x41], "\uFFFDA", "utf-16be", false);
    invalidAll([0x00, 0x41, 0xD8, 0x3D], "A\uFFFD", "utf-16be", false);
    invalidAll([0x00, 0x41, 0xD8, 0x3D, 0x00, 0x42], "A\uFFFDB", "utf-16be", false);
    invalidAll([0x20], "\uFFFD", "utf-16be", false);
    invalidAll([0x00, 0x41, 0x20], "A\uFFFD", "utf-16be", false);
    invalidAll([0x3D, 0xD8, 0x00], "�", "utf-16le", false);
    invalidAll([0xD8, 0x3D, 0xDE], "�", "utf-16be", false);
    invalidAll([0x00, 0xDE], "�", "utf-16le", false);
    invalidAll([0xDE, 0x00], "�", "utf-16be", false);
    flush("utf-16le", [0x3D, 0xD8], false);
    flush("utf-16le", [0x3D, 0xD8], true);
    flush("utf-16be", [0xD8, 0x3D], false);
    flush("utf-16be", [0xD8, 0x3D], true);
    flush("utf-8", [0xF0, 0x9F, 0x98], false);
    flush("utf-8", [0xF0, 0x9F, 0x98], true);
}

export function main(): void {
    valid();
    invalid();
    let message = "";
    try { new TextDecoder("invalid-label"); }
    catch (error) { message = error.message; }
    expect(message.contains("invalid-label") && message.contains("windows-1252"), "unsupported label");
}
