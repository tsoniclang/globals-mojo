import { decode, verified } from "./content";
import { AbortSignal } from "../abort";
import { EventSubscription } from "../events";
import { Connection } from "../network/connection";
import { Body, Header, Request as Message, request } from "../network/http";
import { TlsOptions } from "../network/tls";
import { ReadableStream } from "../streams";
import type { StreamLifetime } from "../streams/read";
import { reportError } from "../subscriptions/report";
import { URL } from "../url";
import { BodyHold } from "./body";
import { dataResponse } from "./data";
import { Headers } from "./headers";
import { NativeRequest, Request } from "./request";
import { FetchInput } from "./handles";
import { checkout, store } from "./pool";
import { NativeResponse, Response } from "./response";

class Lifetime implements StreamLifetime {
    readonly connection: Connection;
    readonly subscription: EventSubscription;

    constructor(connection: Connection, signal: AbortSignal) {
        this.connection = copy(connection);
        const close = copy(connection);
        let active = copy(signal);
        this.subscription = active.onAbort(move((): void => { close.abort(); }));
    }

    finish(): void {
        let link = copy(this.subscription);
        link.close();
        this.connection.abort();
    }

    @drop
    release(this: mut<Lifetime>): void {
        try { this.finish(); } catch (error) { reportError(move(error)); }
    }
}

async function* chunks(
    body: owned<Body>, signal: owned<AbortSignal>, connection: owned<Connection>, key: owned<string>
): AsyncSequence<uint8[]> {
    try {
        while (true) {
            signal.throwIfAborted();
            const part = await body.read();
            signal.throwIfAborted();
            if (part === null) {
                if (body.reusable()) store(key, connection);
                return;
            }
            yield move(part);
        }
    } catch (error) {
        signal.throwIfAborted();
        throw move(error);
    }
}

function hostName(url: URL): string {
    const name = url.hostname();
    if (!name.startsWith("[")) return name;
    return name.slice(name.start.next() ?? name.end, name.end.previous() ?? name.start);
}

function outgoing(url: URL, headers: Headers, size: uint32 | null): Header[] {
    let out: Header[] = [];
    for (const field of headers.entries()) out.add(new Header(field.name, field.value));
    if (!headers.has("host")) out.add(new Header("host", url.host()));
    if (!headers.has("accept")) out.add(new Header("accept", "*/*"));
    if (!headers.has("accept-encoding")) out.add(new Header("accept-encoding", "gzip, deflate"));
    if (size !== null && !headers.has("content-length")) out.add(new Header("content-length", `${size}`));
    return move(out);
}

async function* payload(bytes: owned<uint8[]>): AsyncSequence<uint8[]> {
    yield move(bytes);
}

function idempotent(method: string): boolean {
    return method === "GET" || method === "HEAD" || method === "OPTIONS" || method === "PUT" || method === "DELETE";
}

function redirect(status: uint32): boolean {
    return status === 301 || status === 302 || status === 303 || status === 307 || status === 308;
}

function clearBody(headers: mut<Headers>): void {
    headers.delete("content-length");
    headers.delete("content-encoding");
    headers.delete("content-language");
    headers.delete("content-location");
    headers.delete("content-type");
}

function changeOrigin(headers: mut<Headers>): void {
    headers.delete("host");
    headers.delete("authorization");
    headers.delete("proxy-authorization");
    headers.delete("cookie");
}

class Route {
    url: URL;
    method: string;
    headers: Headers;
    redirects: uint32;
    saved: uint8[] | null;

    constructor(input: Request, address: owned<URL>, saved: owned<uint8[] | null>) {
        this.url = move(address);
        this.method = input.method;
        this.headers = new Headers(input.headers);
        this.redirects = 0;
        this.saved = move(saved);
    }

    message(this: mut<Route>, keep: boolean, source: owned<AsyncSequence<uint8[]> | null>): Message {
        let stream = move(source);
        const saved = replace(this.saved, null);
        const size = saved === null ? null : saved.count;
        if (saved !== null) {
            if (keep) {
                stream = payload([...saved]);
                this.saved = move(saved);
            } else stream = payload(move(saved));
        }
        const target = this.url.pathname() + this.url.search();
        return new Message(this.method, target, outgoing(this.url, this.headers, size), move(stream));
    }

    follow(this: mut<Route>, input: Request, replayable: boolean, status: uint32, fields: Headers): boolean {
        if (!redirect(status) || input.redirect === "manual") return false;
        if (input.redirect === "error") throw new Error("fetch failed");
        const location = fields.get("location");
        if (location === null) return false;
        if (this.redirects === 20) throw new Error("fetch failed");
        this.redirects += 1;
        let next = new URL(location, this.url.href());
        next.setHash("");
        if (next.username() !== "" || next.password() !== "") throw new Error("fetch failed");
        if (next.origin() !== this.url.origin()) changeOrigin(this.headers);
        if (((status === 301 || status === 302) && this.method === "POST") ||
            (status === 303 && this.method !== "GET" && this.method !== "HEAD")) {
            this.method = "GET";
            clearBody(this.headers);
            this.saved = null;
        } else if (!replayable && this.method === input.method) {
            throw new Error("fetch failed");
        }
        this.url = move(next);
        return true;
    }
}

async function exchange(input: owned<Request>, address: owned<URL>, handle: owned<NativeRequest>): Task<Response> {
    let saved: uint8[] | null = null;
    let stream: AsyncSequence<uint8[]> | null = null;
    if (handle.body.present) {
        if (handle.replayable) saved = await handle.body.bytes();
        else stream = handle.body.values();
    }
    let route = new Route(input, move(address), move(saved));
    let retry = false;
    while (true) {
        input.signal.throwIfAborted();
        const secure = route.url.protocol() === "https:";
        if (!secure && route.url.protocol() !== "http:") throw new Error("fetch failed");
        const key = route.url.origin();
        const available = retry ? null : checkout(key);
        const reused = available !== null;
        const connection = move(available) ?? new Connection();
        const lifetime = new Lifetime(connection, input.signal);
        const canRetry = reused && stream === null && idempotent(route.method);
        const message = route.message(canRetry || input.redirect === "follow", replace(stream, null));
        try {
            if (!reused) {
                const host = hostName(route.url);
                const port = uint16.parse(route.url.port()) ?? (secure ? uint16(443) : uint16(80));
                const tls = secure ? new TlsOptions(host) : null;
                await connection.connect(host, port, tls);
            }
            const result = await request(connection, move(message));
            const { status, reason, headers, body } = move(result);
            input.signal.throwIfAborted();
            if (status === 101) throw new Error("fetch failed");
            let fields = new Headers();
            for (const line of headers) fields.append(line.name, line.value);
            if (route.follow(input, handle.replayable, status, fields)) {
                retry = false;
                continue;
            }
            const head = new NativeResponse(int32(status), reason, move(fields), "basic", route.url.href(), route.redirects > 0);
            if (route.method === "HEAD" || status === 204 || status === 205 || status === 304) {
                if (body.reusable()) store(key, connection);
                return new Response(head, new BodyHold());
            }
            const source = chunks(move(body), copy(input.signal), copy(connection), key);
            const decoded = decode(move(source), head.headers.get("content-encoding"));
            const reader = new ReadableStream(move(decoded), move(lifetime));
            return new Response(head, new BodyHold(move(reader), ""));
        } catch (error) {
            input.signal.throwIfAborted();
            if (!canRetry || connection.bytesRead() !== 0) throw move(error);
            retry = true;
        }
    }
}

export async function send(input: owned<Request>): Task<Response> {
    if (input.bodyUsed()) throw new Error("ERR_BODY_USED: The body is already in use");
    input.signal.throwIfAborted();
    let url = new URL(input.url);
    url.setHash("");
    const metadata = input.integrity;
    if (url.protocol() === "data:") return await verified(dataResponse(url, input.signal), metadata);
    let hold = new FetchInput<NativeRequest>();
    input.prepare(hold);
    const answer = await exchange(move(input), move(url), hold.get());
    return await verified(move(answer), metadata);
}
