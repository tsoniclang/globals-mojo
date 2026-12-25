// Owns TextEncoder and the classes of options and results. See docs/lld/text.md.
import { addUtf8, utf8Width } from "./text/utf8";

export class TextEncodeIntoResult {
    readonly read: uint32;
    readonly written: uint32;

    constructor(read: uint32, written: uint32) {
        this.read = read;
        this.written = written;
    }
}

export class TextEncoder {
    readonly encoding: string;

    constructor() {
        this.encoding = "utf-8";
    }

    encode(text: string): uint8[] {
        return text.toBytes();
    }

    // Writes whole characters only. `read` counts in units of UTF-16, as in JavaScript.
    encodeInto(text: string, destination: mut<Slice<uint8>>): TextEncodeIntoResult {
        let read: uint32 = 0;
        let written: uint32 = 0;
        let bytes: uint8[] = [];
        bytes.reserve(4);
        for (const c of text) {
            const width = utf8Width(c);
            if (destination.count - written < width) break;
            bytes.clear();
            addUtf8(bytes, c);
            for (const b of bytes) {
                destination[written] = b;
                written += 1;
            }
            read += c > 0xFFFF ? 2 : 1;
        }
        return new TextEncodeIntoResult(read, written);
    }
}

export class TextDecoderOptions {
    fatal: boolean | null;
    ignoreBOM: boolean | null;

    constructor() {
        this.fatal = null;
        this.ignoreBOM = null;
    }
}

export class TextDecodeOptions {
    stream: boolean | null;

    constructor() {
        this.stream = null;
    }
}
