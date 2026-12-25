import type { AbortSignal } from "../abort";
import type { ReadableStream } from "../streams";
import { URL } from "../url";
import { Blob } from "./blob";
import { BodyHold } from "./body";
import { FormData } from "./formdata";
import { FetchInput } from "./handles";
import { Headers, validateToken } from "./headers";
import type { RequestInit } from "./model";
import { parseForm } from "./multipart";
import {
    checkCache, checkCredentials, checkDuplex, checkMode, checkPriority, checkRedirect, checkReferrerPolicy,
    decodeUtf8, linkedSignal
} from "./validation";

export class NativeRequest implements Copyable {
    readonly body: BodyHold;
    readonly replayable: boolean;

    constructor(body: owned<BodyHold>, replayable: boolean) {
        this.body = move(body);
        this.replayable = replayable;
    }
}

function original(base: Request): NativeRequest {
    let input = new FetchInput<NativeRequest>();
    base.prepare(input);
    return input.get();
}

function methodName(text: string): string {
    validateToken(text);
    const name = text.upper();
    if (name === "TRACE" || name === "CONNECT" || name === "TRACK") {
        throw new Error("ERR_INVALID_ARG_VALUE: Forbidden request method");
    }
    if (name === "GET" || name === "PUT" || name === "POST" || name === "DELETE" || name === "HEAD" || name === "OPTIONS") {
        return name;
    }
    return text;
}

function address(text: string): string {
    if (!URL.canParse(text)) throw new Error("ERR_INVALID_ARG_VALUE: Invalid request URL");
    const url = new URL(text);
    if (url.username() !== "" || url.password() !== "") throw new Error("ERR_INVALID_ARG_VALUE: Credentials in URL");
    return url.href();
}

function requestBody(base: Request | null, init: RequestInit | null, method: string): BodyHold {
    if (base !== null && base.bodyUsed()) throw new Error("ERR_BODY_USED: The body is already in use");
    const get = method === "GET" || method === "HEAD";
    if (init === null || init.body === null) {
        if (base === null) return new BodyHold();
        const handle = original(base);
        if (get && handle.body.present) throw new Error("ERR_INVALID_ARG_VALUE: A GET or HEAD cannot have a body");
        return handle.body.clone();
    }
    if (get) throw new Error("ERR_INVALID_ARG_VALUE: A GET or HEAD cannot have a body");
    if (is<string>(init.body)) return new BodyHold(init.body);
    if (is<uint8[]>(init.body)) return new BodyHold(init.body);
    if (is<FormData>(init.body)) return new BodyHold(init.body);
    if (is<Blob>(init.body)) return new BodyHold(init.body);
    if (init.keepalive ?? false) throw new Error("ERR_INVALID_ARG_VALUE: A stream cannot be sent with keepalive");
    return new BodyHold(copy(init.body));
}

function signalFor(base: Request | null, init: RequestInit | null): AbortSignal {
    if (init !== null && init.signal !== null) return linkedSignal(init.signal);
    if (base !== null) return linkedSignal(base.signal);
    return linkedSignal(null);
}

function fields(base: Request | null, init: RequestInit | null, body: BodyHold): Headers {
    let out: Headers;
    if (init !== null && init.headers !== null) out = new Headers(init.headers);
    else if (base !== null) out = new Headers(base.headers);
    else out = new Headers();
    if (body.type !== "" && !out.has("content-type")) out.set("content-type", body.type);
    return move(out);
}

class RequestHead {
    readonly url: string;
    readonly method: string;
    readonly headers: Headers;
    readonly redirect: string;
    readonly mode: string;
    readonly credentials: string;
    readonly cache: string;
    readonly integrity: string;
    readonly keepalive: boolean;
    readonly destination: string;
    readonly referrer: string;
    readonly referrerPolicy: string;
    readonly signal: AbortSignal;
    readonly handle: NativeRequest;

    constructor(text: string, base: Request | null, init: RequestInit | null) {
        this.url = address(text);
        const method = init === null ? null : init.method;
        this.method = methodName(method ?? (base === null ? "GET" : base.method));
        const redirect = init === null ? null : checkRedirect(init.redirect);
        this.redirect = redirect ?? (base === null ? "follow" : base.redirect);
        const mode = init === null ? null : checkMode(init.mode);
        this.mode = mode ?? (base === null ? "cors" : base.mode);
        const credentials = init === null ? null : checkCredentials(init.credentials);
        this.credentials = credentials ?? (base === null ? "same-origin" : base.credentials);
        const cache = init === null ? null : checkCache(init.cache);
        this.cache = cache ?? (base === null ? "default" : base.cache);
        const integrity = init === null ? null : init.integrity;
        this.integrity = integrity ?? (base === null ? "" : base.integrity);
        const alive = init === null ? null : init.keepalive;
        this.keepalive = alive ?? (base === null ? false : base.keepalive);
        this.destination = "";
        const referrer = init === null ? null : init.referrer;
        this.referrer = referrer ?? (base === null ? "about:client" : base.referrer);
        const policy = init === null ? null : checkReferrerPolicy(init.referrerPolicy);
        this.referrerPolicy = policy ?? (base === null ? "" : base.referrerPolicy);
        if (init !== null) {
            checkDuplex(init.duplex);
            checkPriority(init.priority);
        }
        if (this.mode === "navigate" || (this.cache === "only-if-cached" && this.mode !== "same-origin")) {
            throw new Error("ERR_INVALID_ARG_VALUE: Incompatible request mode");
        }
        this.signal = signalFor(base, init);
        const body = requestBody(base, init, this.method);
        this.headers = fields(base, init, body);
        let replayable = true;
        if (init !== null && init.body !== null) replayable = !is<ReadableStream>(init.body);
        else if (base !== null) replayable = original(base).replayable;
        this.handle = new NativeRequest(move(body), replayable);
    }
}

export class Request implements Copyable {
    private readonly handle: NativeRequest;
    readonly url: string;
    readonly method: string;
    readonly headers: Headers;
    readonly redirect: string;
    readonly mode: string;
    readonly credentials: string;
    readonly cache: string;
    readonly integrity: string;
    readonly keepalive: boolean;
    readonly destination: string;
    readonly referrer: string;
    readonly referrerPolicy: string;
    readonly signal: AbortSignal;

    constructor(input: string) {
        const head = new RequestHead(input, null, null);
        this.url = head.url;
        this.method = head.method;
        this.headers = copy(head.headers);
        this.redirect = head.redirect;
        this.mode = head.mode;
        this.credentials = head.credentials;
        this.cache = head.cache;
        this.integrity = head.integrity;
        this.keepalive = head.keepalive;
        this.destination = head.destination;
        this.referrer = head.referrer;
        this.referrerPolicy = head.referrerPolicy;
        this.signal = copy(head.signal);
        this.handle = copy(head.handle);
    }
    constructor(input: string, init: RequestInit) {
        const head = new RequestHead(input, null, init);
        this.url = head.url;
        this.method = head.method;
        this.headers = copy(head.headers);
        this.redirect = head.redirect;
        this.mode = head.mode;
        this.credentials = head.credentials;
        this.cache = head.cache;
        this.integrity = head.integrity;
        this.keepalive = head.keepalive;
        this.destination = head.destination;
        this.referrer = head.referrer;
        this.referrerPolicy = head.referrerPolicy;
        this.signal = copy(head.signal);
        this.handle = copy(head.handle);
    }
    constructor(input: URL) {
        const head = new RequestHead(input.href(), null, null);
        this.url = head.url;
        this.method = head.method;
        this.headers = copy(head.headers);
        this.redirect = head.redirect;
        this.mode = head.mode;
        this.credentials = head.credentials;
        this.cache = head.cache;
        this.integrity = head.integrity;
        this.keepalive = head.keepalive;
        this.destination = head.destination;
        this.referrer = head.referrer;
        this.referrerPolicy = head.referrerPolicy;
        this.signal = copy(head.signal);
        this.handle = copy(head.handle);
    }
    constructor(input: URL, init: RequestInit) {
        const head = new RequestHead(input.href(), null, init);
        this.url = head.url;
        this.method = head.method;
        this.headers = copy(head.headers);
        this.redirect = head.redirect;
        this.mode = head.mode;
        this.credentials = head.credentials;
        this.cache = head.cache;
        this.integrity = head.integrity;
        this.keepalive = head.keepalive;
        this.destination = head.destination;
        this.referrer = head.referrer;
        this.referrerPolicy = head.referrerPolicy;
        this.signal = copy(head.signal);
        this.handle = copy(head.handle);
    }
    constructor(input: Request) {
        const head = new RequestHead(input.url, input, null);
        this.url = head.url;
        this.method = head.method;
        this.headers = copy(head.headers);
        this.redirect = head.redirect;
        this.mode = head.mode;
        this.credentials = head.credentials;
        this.cache = head.cache;
        this.integrity = head.integrity;
        this.keepalive = head.keepalive;
        this.destination = head.destination;
        this.referrer = head.referrer;
        this.referrerPolicy = head.referrerPolicy;
        this.signal = copy(head.signal);
        this.handle = copy(head.handle);
    }
    constructor(input: Request, init: RequestInit) {
        const head = new RequestHead(input.url, input, init);
        this.url = head.url;
        this.method = head.method;
        this.headers = copy(head.headers);
        this.redirect = head.redirect;
        this.mode = head.mode;
        this.credentials = head.credentials;
        this.cache = head.cache;
        this.integrity = head.integrity;
        this.keepalive = head.keepalive;
        this.destination = head.destination;
        this.referrer = head.referrer;
        this.referrerPolicy = head.referrerPolicy;
        this.signal = copy(head.signal);
        this.handle = copy(head.handle);
    }

    prepare(target: mut<FetchInput<NativeRequest>>): void { target.value = copy(this.handle); }
    bodyUsed(): boolean { return this.handle.body.used(); }
    body(this: mut<Request>): ReadableStream | null { return this.handle.body.body(); }
    values(this: mut<Request>): AsyncSequence<uint8[]> | null { return this.handle.body.values(); }
    async bytes(this: mut<Request>): Task<uint8[]> { return await this.handle.body.bytes(); }
    async text(this: mut<Request>): Task<string> { return decodeUtf8(await this.handle.body.bytes()); }
    async blob(this: mut<Request>): Task<Blob> {
        const type = this.headers.get("content-type") ?? "";
        return new Blob(await this.handle.body.bytes(), type);
    }

    async formData(this: mut<Request>): Task<FormData> {
        const type = this.headers.get("content-type") ?? "";
        return parseForm(await this.handle.body.bytes(), type);
    }

    clone(this: mut<Request>): Request { return new Request(this); }
}
