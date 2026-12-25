import { fetch, RequestInit, Response, socketDelay } from "js:globals";

declare function argument(index: uint32): string;
declare function fixture(name: string): string;

async function check(url: string): Task<void> {
    let response = await fetch(url);
    if (response.status !== 200 || (await response.text()) !== "ok") throw new Error(url);
}

async function refused(url: string, method: string): Task<void> {
    let init = new RequestInit();
    init.method = method;
    if (method === "POST") init.body = "abc";
    try {
        const result = await fetch(url, move(init));
    } catch {
        return;
    }
    throw new Error("repeated a request after the transport failed");
}

async function text(response: owned<Response>, expected: string): Task<void> {
    if (!response.ok || (await response.text()) !== expected) throw new Error("expected " + expected);
}

async function redirected(root: string, code: int32, method: string, expected: string): Task<void> {
    let init = new RequestInit();
    init.method = method;
    init.body = "payload";
    const result = await fetch(root + "/location?code=" + `${code}`, move(init));
    if (!result.redirected || result.url !== root + "/echo") throw new Error("redirect");
    await text(move(result), expected);
}

async function reject(url: string, init: owned<RequestInit>): Task<void> {
    try {
        const response = await fetch(url, move(init));
    } catch (error) {
        if (!error.message.contains("fetch failed")) throw move(error);
        return;
    }
    throw new Error("accepted invalid redirect");
}

async function content(root: string): Task<void> {
    await redirected(root, 302, "POST", "GET:");
    await redirected(root, 303, "POST", "GET:");
    await redirected(root, 307, "PUT", "PUT:payload");
    await redirected(root, 308, "PUT", "PUT:payload");
    let manual = new RequestInit();
    manual.redirect = "manual";
    let answer = await fetch(root + "/manual", move(manual));
    if (answer.status !== 302 || (answer.headers.get("location") ?? "") !== "/echo" ||
        (await answer.text()) !== "manual") throw new Error("manual redirect");
    let failure = new RequestInit();
    failure.redirect = "error";
    await reject(root + "/manual", move(failure));
    await reject(root + "/loop", new RequestInit());
    let empty = await fetch(root + "/status");
    if (empty.status !== 204 || empty.body() !== null || (await empty.text()) !== "") throw new Error("204");
    await text(await fetch(root + "/gzip"), "decoded");
    await text(await fetch(root + "/deflate"), "decoded");
    await text(await fetch(root + "/br"), "decoded");
    let response = await fetch(root + "/cookie");
    const cookies = response.headers.getSetCookie();
    if (cookies.count !== 2 || cookies[0] !== "a=1; Path=/" || cookies[1] !== "b=2; Path=/") throw new Error("cookies");
    await text(move(response), "cookies");
}

export async function main(): Task<void> {
    const mode = argument(1);
    if (mode === "") return;
    const root = argument(2);
    if (mode === "content") {
        await content(root);
        return;
    }
    if (mode === "pool") {
        for (let i = 0; i < 100; i += 1) await check(root);
        return;
    }
    await check(root);
    if (mode === "closed") await socketDelay(100);
    if (mode === "post" || mode === "partial") {
        await refused(root + "/next", mode === "post" ? "POST" : "GET");
        return;
    }
    if (mode === "put") {
        let init = new RequestInit();
        init.method = "PUT";
        init.body = "abc";
        let result = await fetch(root + "/next", move(init));
        if ((await result.text()) !== "ok") throw new Error("PUT retry");
        return;
    }
    await check(root + "/next");
}
