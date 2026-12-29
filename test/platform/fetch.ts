import { Blob, FormData, Request, RequestInit, Response, console } from "js:globals";

async function alias(): Task<void> {
    let init = new RequestInit();
    init.method = "POST";
    init.body = "held";
    let base = new Request("https://example.invalid", init);
    let other = copy(base);
    if (await other.text() !== "held" || !base.bodyUsed()) throw new Error("request body slot");
    let errors = 0;
    try { base.clone(); }
    catch (error) { if (error.message.startsWith("ERR_BODY_USED:")) errors += 1; }
    try { await base.text(); }
    catch (error) { if (error.message.startsWith("ERR_BODY_USED:")) errors += 1; }
    if (errors !== 2) throw new Error("accepted a consumed alias");
}

function takeClone(): Response {
    let body = new Response("read one branch");
    return body.clone();
}

async function ranges(): Task<void> {
    const blob = new Blob("abcdef", "text/plain");
    const tail = blob.slice(-4, 9999);
    if (await tail.slice(-3, -1).text() !== "de") throw new Error("nested range");
    if (blob.slice(-9999, -2).size !== 4 || blob.slice(99).size !== 0) throw new Error("bounds");
    let one = takeClone();
    if (await one.text() !== "read one branch") throw new Error("clone lost after source release");
}

async function multipart(): Task<void> {
    let form = new FormData();
    form.append("na\"mé;tag\nkey", "a\rb\nc\r\nd");
    form.append("f", "✓");
    const binary: uint8[] = [0, 255];
    form.append("file", new Blob(binary, "text/plain"), "δ\"\r\n.txt");
    let response = new Response(form);
    let clone = response.clone();
    const data = await response.bytes();
    const entries = await clone.formData();
    const items = entries.entries();
    if (items[0].name !== "na\"mé;tag\r\nkey" || (items[2].fileName ?? "") !== "δ\"\r\n.txt") {
        throw new Error("multipart escaping");
    }
    let text = "";
    for (const byte of data) text = text + `${byte},`;
    console.log(response.headers.get("content-type") ?? "");
    console.log(text);
}

export async function main(): Task<void> {
    await alias();
    await ranges();
    await multipart();
}
