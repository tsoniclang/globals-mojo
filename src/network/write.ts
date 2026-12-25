import { Header, Format, requestLine, statusLine } from "./headers";
import { headLimit, fieldLimit, checkSize } from "./framing";
import { Connection } from "./connection";
import { hexDigit } from "../text/hex";

function append(bytes: mut<uint8[]>, value: string): void {
    for (const code of value) {
        checkSize(bytes.count + 1, headLimit);
        bytes.add(uint8(code));
    }
}

function crlf(bytes: mut<uint8[]>): void {
    checkSize(bytes.count + 2, headLimit);
    bytes.add(13);
    bytes.add(10);
}

function headBytes(line: string, fields: Header[]): uint8[] {
    checkSize(fields.count, fieldLimit);
    let bytes: uint8[] = [];
    append(bytes, line);
    crlf(bytes);
    for (const entry of fields) {
        append(bytes, entry.name);
        append(bytes, ": ");
        append(bytes, entry.value);
        crlf(bytes);
    }
    crlf(bytes);
    return move(bytes);
}

export class Output {
    readonly head: uint8[];
    readonly chunked: boolean;
    readonly length: uint64 | null;
    readonly persistent: boolean;

    constructor(line: string, headers: owned<Header[]>, stream: boolean) {
        const format = new Format(headers);
        if (format.transfer && !format.chunked) {
            throw new Error("HPE_INVALID_TRANSFER_ENCODING: Expected final chunked coding");
        }
        const length = format.length;
        if (!stream && length !== null && length !== 0) {
            throw new Error("ERR_HTTP_CONTENT_LENGTH_MISMATCH: Missing body");
        }
        this.chunked = format.chunked || (stream && length === null);
        if (this.chunked && !format.chunked) headers.add(new Header("Transfer-Encoding", "chunked"));
        this.length = length;
        this.persistent = !format.close;
        this.head = headBytes(line, headers);
    }
}

export function outgoing(method: string, target: string, headers: owned<Header[]>, stream: boolean): Output {
    return new Output(requestLine(method, target, "HTTP/1.1"), move(headers), stream);
}

export function answer(status: uint32, reason: string, headers: owned<Header[]>, stream: boolean): Output {
    return new Output(statusLine(status, reason, "HTTP/1.1"), move(headers), stream);
}

function chunk(bytes: Slice<uint8>): uint8[] {
    // The size of a nonempty list fits in eight hex digits.
    let prefix: uint8[10] = [0, 0, 0, 0, 0, 0, 0, 0, 13, 10];
    let start: uint32 = 8;
    let value = bytes.count;
    while (value > 0) {
        start -= 1;
        prefix[start] = hexDigit(value % 16);
        value = value / 16;
    }
    return [...prefix.slice(start), ...bytes, 13, 10];
}

export async function send(
    connection: owned<Connection>, source: owned<AsyncSequence<uint8[]> | null>, chunked: boolean, length: uint64 | null
): Task<void> {
    let remaining = length ?? 0;
    if (source !== null) {
        for await (const bytes of move(source)) {
            if (bytes.count === 0) continue;
            if (length !== null) {
                if (remaining < uint64(bytes.count)) throw new Error("ERR_HTTP_CONTENT_LENGTH_MISMATCH: Too many bytes");
                remaining -= uint64(bytes.count);
            }
            if (chunked) await connection.upload(chunk(bytes));
            else await connection.upload(move(bytes));
        }
    }
    if (remaining !== 0) throw new Error("ERR_HTTP_CONTENT_LENGTH_MISMATCH: Too few bytes");
    if (chunked) await connection.upload([48, 13, 10, 13, 10]);
}
