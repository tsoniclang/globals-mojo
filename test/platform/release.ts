import { console, fetch } from "js:globals";

async function before(url: string): Task<void> {
    const pending = fetch(url + "/early");
    let check = await fetch(url + "/wait");
    console.log(await check.text());
}

async function after(url: string): Task<void> {
    let pending = await fetch(url + "/unread");
    if (pending.status !== 200) throw new Error("headers");
}

async function values(url: string): Task<void> {
    let pending = await fetch(url + "/values");
    const sequence = pending.values();
}

async function dropRead(url: string): Task<void> {
    let request = await fetch(url + "/read");
    const pending = request.readChunk();
}

async function reader(url: string): Task<void> {
    let pending = await fetch(url + "/reader");
    const body = pending.body();
    if (body !== null) {
        const source = body.getReader();
        const item = source.read();
    }
}

async function idle(url: string): Task<void> {
    let request = await fetch(url + "/idle");
    const body = request.body();
    if (body === null) throw new Error("no body");
    const first = body.getReader();
    const last = copy(first);
}

export async function main(): Task<void> {
    const url = "http://127.0.0.1:0";
    await before(url);
    await after(url);
    await values(url);
    await reader(url);
    await dropRead(url);
    await idle(url);
    let check = await fetch(url + "/check");
    console.log(await check.text());
}
