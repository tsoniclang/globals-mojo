import { ContentDecoder } from "../streams/compression";
import { crypto } from "../crypto";
import { encodeBytes } from "../text/base64";
import { NativeResponse, Response } from "./response";
import { BodyHold } from "./body";

async function* decoded(
    input: owned<AsyncSequence<uint8[]>>, format: owned<string>
): AsyncSequence<uint8[]> {
    const decoder = new ContentDecoder(format);
    for await (const data of move(input)) {
        let pieces = decoder.process(data, false);
        for (let i: uint32 = 0; i < pieces.count; i += 1) yield replace(pieces[i], []);
    }
    let tail = decoder.process([], true);
    for (let i: uint32 = 0; i < tail.count; i += 1) yield replace(tail[i], []);
}

export function decode(input: owned<AsyncSequence<uint8[]>>, header: string | null): AsyncSequence<uint8[]> {
    if (header === null || header === "") return move(input);
    const labels = header.lower().split(",");
    let formats: string[] = [];
    for (const label of labels) {
        const format = label.trim();
        if (format === "gzip" || format === "x-gzip") formats.add("gzip");
        else if (format === "deflate" || format === "x-deflate") formats.add("deflate");
        else if (format === "br") formats.add("br");
        else if (format !== "identity") return move(input);
    }
    let result = move(input);
    while (formats.count > 0) result = decoded(move(result), formats.remove(formats.count - 1));
    return move(result);
}

function strength(name: string): int32 {
    if (name === "sha512") return 512;
    if (name === "sha384") return 384;
    if (name === "sha256") return 256;
    return 0;
}

function unpad(value: string): string {
    const first = value.find("=");
    if (first === null) return value;
    const suffix = value.slice(first);
    if (suffix !== "=" && suffix !== "==") return value;
    return value.slice(value.start, first);
}

export async function verified(input: owned<Response>, integrity: owned<string>): Task<Response> {
    if (integrity.isEmpty) return move(input);
    let size = 0;
    let allowed: string[] = [];
    for (const item of integrity.replaceAll("\t", " ").replaceAll("\n", " ").replaceAll("\r", " ").split(" ")) {
        const dash = item.find("-");
        if (dash === null) continue;
        const bits = strength(item.slice(item.start, dash));
        if (bits === 0 || bits < size) continue;
        if (bits > size) {
            size = bits;
            allowed = [];
        }
        const value = item.slice(dash.next() ?? item.end);
        const hash = value.slice(value.start, value.find("?") ?? value.end);
        allowed.add(unpad(hash.replaceAll("-", "+").replaceAll("_", "/")));
    }
    if (size === 0) return move(input);
    let response = move(input);
    const bytes = await response.bytes();
    const digest = await crypto.subtle().digest("SHA-" + `${size}`, [...bytes]);
    const actual = unpad(encodeBytes(digest, false));
    for (const expected of allowed) {
        if (actual === expected) return new Response(new NativeResponse(response), new BodyHold(bytes));
    }
    throw new Error("fetch failed: integrity mismatch");
}
