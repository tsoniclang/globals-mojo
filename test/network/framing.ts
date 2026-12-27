import { Decoder, Header, Payload, Reply, answer, fieldLimit, headLimit, chunkLineLimit, requestLine, statusLine } from "js:globals";

function text(data: uint8[]): string {
    const result = string.fromBytes(data);
    if (result === null) throw new Error("invalid text in fixture");
    return result;
}

function fields(list: Header[]): string {
    let out = "";
    for (const entry of list) out = out + "|" + entry.name + "=" + entry.value;
    return out;
}

class Trial {
    decoder: Decoder;
    final: boolean;
    heads: string;
    data: uint8[];
    extra: string;

    constructor(method: string, count: uint32) {
        this.decoder = new Decoder(method !== "", method, count);
        this.final = false;
        this.heads = "";
        this.data = [];
        this.extra = "";
    }

    give(this: mut<Trial>, part: owned<uint8[]>): void {
        if (this.decoder.done()) {
            this.extra = this.extra + text(part);
            return;
        }
        this.decoder.put(move(part));
        while (!this.final) {
            const head = this.decoder.head();
            if (head === null) return;
            const status = head.status;
            this.final = status < 100 || status === 101 || status >= 200;
            const line = status === 0 ? requestLine(head.method, head.target, head.version)
                : statusLine(status, head.reason, head.version);
            this.heads = this.heads + line + fields(head.headers) + ";";
        }
        while (!this.decoder.done()) {
            const bytes = this.decoder.read();
            if (bytes === null) break;
            for (const byte of bytes) this.data.add(byte);
        }
        if (this.decoder.done()) this.extra = text(this.decoder.rest());
    }

    run(this: mut<Trial>, bytes: uint8[], split: uint32): string {
        if (split > bytes.count) {
            for (const byte of bytes) this.give([byte]);
        } else {
            this.give([...bytes.slice(0, split)]);
            this.give([...bytes.slice(split)]);
        }
        if (!this.decoder.done()) this.decoder.end();
        if (!this.final || !this.decoder.done()) throw new Error("missing message");
        const tail = fields(this.decoder.trailers());
        const upgraded = this.decoder.upgraded() ? "+" : "";
        return this.heads + text(this.data) + tail + "/" + upgraded + this.extra;
    }
}

function splitEvery(method: string, input: string, expected: string): void {
    const bytes = input.toBytes();
    let split: uint32 = 0;
    while (split <= bytes.count + 1) {
        let trial = new Trial(method, fieldLimit);
        const result = trial.run(bytes, split);
        if (result !== expected) throw new Error(`split ${split}: ${result}`);
        split += 1;
    }
}

function rejected(input: string, split: uint32, count: uint32): void {
    let trial = new Trial(input.startsWith("HTTP/") ? "GET" : "", count);
    try {
        trial.run(input.toBytes(), split);
    } catch (error) {
        if (!error.message.startsWith("HPE_")) throw move(error);
        try {
            trial.decoder.put("HTTP/1.1 200 OK\r\n\r\n".toBytes());
        } catch (closed) {
            if (closed.message.startsWith("HPE_CLOSED_CONNECTION")) return;
            throw move(closed);
        }
        throw new Error("accepted after failure");
    }
    throw new Error(`accepted invalid message at ${split}`);
}

function bad(input: string): void {
    let i: uint32 = 0;
    while (i <= input.byteCount + 1) {
        rejected(input, i, fieldLimit);
        i += 1;
    }
}

function accepted(): void {
    const ok = "HTTP/1.1 200 OK";
    const fixed = "Content-Length: 3";
    const encoded = "Transfer-Encoding: gzip; f=\"a,b\", chunked";
    splitEvery("GET", ok + "\r\n" + fixed + "\r\n\r\nabc" + ok, ok + "|Content-Length=3;abc/" + ok);
    splitEvery("GET", "HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 103 Hints\r\nLink: /\r\n\r\n" + ok
        + "\r\nX:  a\t\r\nx:b\r\n" + encoded + "\r\n\r\n2;z=\"a;b\"\r\nab\r\n1;a\r\nc\r\n0\r\nX: T\r\nX: S\r\n\r\nnext",
        "HTTP/1.1 100 Continue;HTTP/1.1 103 Hints|Link=/;" + ok
        + "|X=a|x=b|Transfer-Encoding=gzip; f=\"a,b\", chunked;abc|X=T|X=S/next");
    splitEvery("GET", "HTTP/1.1 101 Switch\r\n\r\nWS", "HTTP/1.1 101 Switch;/+WS");
    splitEvery("CONNECT", ok + "\r\n\r\ntunnel", ok + ";/+tunnel");
    splitEvery("HEAD", ok + "\r\n" + fixed + "\r\n\r\nabc", ok + "|Content-Length=3;/abc");
    splitEvery("GET", "HTTP/1.1 304 Same\r\n\r\nnext", "HTTP/1.1 304 Same;/next");
    splitEvery("GET", "HTTP/1.1 204 Empty\r\n\r\nnext", "HTTP/1.1 204 Empty;/next");
    splitEvery("GET", "HTTP/1.1 200\r\n" + fixed + "\r\n\r\nabc", "HTTP/1.1 200 |Content-Length=3;abc/");
    splitEvery("GET", "HTTP/1.0 200 OK\r\n\r\nabc", "HTTP/1.0 200 OK;abc/");
    splitEvery("GET", ok + "\r\nX:\r\nY: a:b\tc\r\n\r\n", ok + "|X=|Y=a:b\tc;/");
    const mixed: uint8[] = [...(ok + "\r\nX: ").toBytes(), 233, 58, 255, 13, 10, 13, 10];
    let at: uint32 = 0;
    while (at <= mixed.count + 1) {
        let trial = new Trial("GET", fieldLimit);
        if (trial.run(mixed, at) !== ok + "|X=é:ÿ;/") throw new Error("split Latin-1");
        at += 1;
    }
    splitEvery("", "POST / HTTP/1.1\r\n" + fixed + "\r\n\r\nabc", "POST / HTTP/1.1|Content-Length=3;abc/");
    splitEvery("", "GET / HTTP/1.1\r\n\r\nnext", "GET / HTTP/1.1;/next");
}

function failures(): void {
    const line = "HTTP/1.1 200 OK\r\n";
    const chunks = line + "Transfer-Encoding: chunked\r\n\r\n";
    bad("HTTP/1.1 20\r\n\r\n");
    bad("GET /\r\n\r\n");
    bad("HTTP/1.0 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n");
    bad("POST / HTTP/1.0\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n");
    bad("HTTP/1.1 20 OK\r\n\r\n");
    bad(line + "x: a\n\r\n");
    bad(line + ":\r\n\r\n");
    bad(line + "missing\r\n\r\n");
    bad(line + "x: a\r\nb : b\r\n\r\n");
    bad(line + "x: a\r\n b\r\n\r\n");
    bad(line + "x: a\0b\r\n\r\n");
    bad(line + "x: a\r");
    bad(line + "Content-Length: 3\r\n\r\na");
    bad(line + "Content-Length: 1\r\nContent-Length: 1\r\n\r\na");
    bad(line + "Content-Length: 0\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n");
    const lengths = ["", "+1", "-2", "18446744073709551616", "0x10", "1,1"];
    for (const length of lengths) bad(line + "Content-Length: " + length + "\r\n\r\n");
    bad(line + "Transfer-Encoding: chunked, gzip\r\n\r\n");
    bad(line + "Transfer-Encoding: chunked, chunked\r\n\r\n");
    bad(chunks + "10000000000000000\r\n");
    bad(chunks + "x\r\n");
    bad(chunks + "0;x=\"oops\r\n\r\n");
    bad(chunks + "1\r\naZ\r\n0\r\n\r\n");
    bad(chunks + "2\r\na");
    bad(chunks + "0\r\nContent-Length: 2\r\n\r\n");
    bad(chunks + "0\r\nX: ok\r");
}

function repeated(count: uint32): string {
    let bytes: uint8[] = [];
    while (bytes.count < count) bytes.add(97);
    return text(bytes);
}

function limits(): void {
    const first = "HTTP/1.1 204 Empty\r\nX:";
    const limit = first + repeated(headLimit - first.byteCount - 4);
    let trial = new Trial("GET", fieldLimit);
    trial.run((limit + "\r\n\r\n").toBytes(), 1);
    rejected(limit + "z\r\n\r\n", 2, fieldLimit);
    rejected(first + "a\r\nY:b\r\n\r\n", 3, 1);
    rejected("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n1;" + repeated(chunkLineLimit), 1, fieldLimit);
}

function payload(): void {
    const head = answer(200, "OK", [], true, new Reply(false, null, true, 0, null));
    const omitted = answer(200, "OK", [new Header("Content-Length", "5")], false, new Reply(false, null, true, 0, null));
    if (!text(omitted.head).contains("Content-Length: 5") || omitted.length !== null) throw new Error("HEAD");
    const legacy = answer(200, "OK", [], true, new Reply(true, null, false, 0, null));
    if (legacy.chunked || legacy.persistent || text(legacy.head).contains("chunked")) throw new Error("HTTP/1.0");
    let chunks = new Payload(head.chunked, head.length);
    const empty = chunks.piece([]);
    if (empty.count !== 0) throw new Error("unexpected terminator");
    const first = chunks.piece([97, 98]);
    const last = chunks.end([new Header("X", "A"), new Header("X", "B")]);
    splitEvery("GET", text(head.head) + text(first) + text(last), "HTTP/1.1 200 OK|Transfer-Encoding=chunked;ab|X=A|X=B/");
    let exact = new Payload(false, 1);
    if (text(exact.piece([97])) !== "a" || exact.end([]).count !== 0) throw new Error("wrong length");
    let rejected: uint32 = 0;
    try { exact.end([]); }
    catch (error) { if (error.message.startsWith("ERR_STREAM_WRITE_AFTER_END")) rejected += 1; else throw move(error); }
    let more = new Payload(false, 1);
    try { more.piece([97, 98]); }
    catch (error) { if (error.message.startsWith("ERR_HTTP_CONTENT_LENGTH_MISMATCH")) rejected += 1; else throw move(error); }
    let less = new Payload(false, 1);
    try { less.end([]); }
    catch (error) { if (error.message.startsWith("ERR_HTTP_CONTENT_LENGTH_MISMATCH")) rejected += 1; else throw move(error); }
    let framing = new Payload(true, null);
    try { framing.end([new Header("Content-Length", "1")]); }
    catch (error) { if (error.message.startsWith("HPE_INVALID_HEADER_TOKEN")) rejected += 1; else throw move(error); }
    if (rejected !== 4) throw new Error("invalid output accepted");
}

function outputFields(): void {
    const config = new Reply(false, "Sun, 06 Nov 1994 08:49:37 GMT", true, 5000, 3);
    const auto = answer(200, "OK", [], true, config);
    const expected = "HTTP/1.1 200 OK\r\ncontent-length: 3\r\ndate: Sun, 06 Nov 1994 08:49:37 GMT\r\n"
        + "connection: keep-alive\r\nkeep-alive: timeout=5\r\n\r\n";
    if (auto.length === null || auto.length !== uint64(3) || text(auto.head) !== expected || auto.chunked) throw new Error("defaults");
    const explicit = answer(200, "OK", [new Header("Date", "none"), new Header("CONNECTION", "close"),
        new Header("Content-Length", "3")], true, config);
    const whole = "HTTP/1.1 200 OK\r\nDate: none\r\nCONNECTION: close\r\nContent-Length: 3\r\n\r\n";
    if (explicit.persistent || text(explicit.head) !== whole) throw new Error("overridden fields");
    const latin = answer(200, "OK", [new Header("X", "é")], false, new Reply(false, null, true, 0, null));
    const index = "HTTP/1.1 200 OK\r\nX: ".byteCount;
    if (latin.head[index] !== 233 || latin.head[index + 1] !== 13) throw new Error("Latin-1");
    let many: Header[] = [];
    for (let i: uint32 = 0; i < fieldLimit; i += 1) many.add(new Header("Y", "1"));
    try { answer(200, "OK", move(many), true, config); }
    catch (error) { if (error.message.startsWith("HPE_HEADER_OVERFLOW:")) return; else throw move(error); }
    throw new Error("automatic fields not counted");
}

export function main(): void {
    outputFields();
    payload();
    accepted();
    failures();
    limits();
}
