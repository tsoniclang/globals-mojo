import { AbortController, fetch, RequestInit } from "js:globals";

async function expect(url: string, text: string): Task<void> {
    let response = await fetch(url);
    if ((await response.text()) !== text) throw new Error(url);
}

async function reject(url: string, init: owned<RequestInit>): Task<void> {
    try {
        const response = await fetch(url, move(init));
    } catch (error) {
        if (!error.message.contains("fetch failed")) throw move(error);
        return;
    }
    throw new Error("expected a failure for " + url);
}

async function integrity(): Task<void> {
    const url = "data:,hello";
    let init = new RequestInit();
    init.integrity = "sha256-LPJNul+wow4m6DsqxbninhsWHlwfp0JecwQzYpOLmCQ=";
    let good = await fetch(url, move(init));
    let mixed = new RequestInit();
    if (good.bodyUsed() || (await good.text()) !== "hello") throw new Error("verified body");
    mixed.integrity = "sha256-LPJNul+wow4m6DsqxbninhsWHlwfp0JecwQzYpOLmCQ= sha384-AAAA";
    await reject(url, move(mixed));
}

async function abortAfterHead(): Task<void> {
    let controller = new AbortController();
    let init = new RequestInit();
    init.signal = copy(controller.signal);
    let response = await fetch("data:,abort%20me", move(init));
    controller.abort("stop");
    try {
        const text = await response.text();
    } catch (error) {
        if (error.message !== "AbortError: stop") throw move(error);
        return;
    }
    throw new Error("aborted data body remained readable");
}

export async function main(): Task<void> {
    let response = await fetch("data:,A%20B%00%FF#fragment");
    if ((response.headers.get("content-type") ?? "") !== "text/plain;charset=US-ASCII") throw new Error("type");
    if (response.url !== "data:,A%20B%00%FF") throw new Error("fragment");
    const bytes = await response.bytes();
    if (bytes.count !== 5 || bytes[0] !== 65 || bytes[1] !== 32 || bytes[2] !== 66 ||
        bytes[3] !== 0 || bytes[4] !== 255) throw new Error("data bytes");
    await expect("data:;base64,aGVsbG8", "hello");
    await expect("data:;base64,aGVsbG8%3D", "hello");
    await expect("data:,A%2GB%", "A%2GB%");
    await expect("data:text/plain,alpha?beta=1&gamma=2#hidden", "alpha?beta=1&gamma=2");
    await reject("data:;base64,!!!!", new RequestInit());
    await reject("data:text/plain", new RequestInit());
    await integrity();
    await abortAfterHead();
}
