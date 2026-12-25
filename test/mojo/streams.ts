import { ReadableStreamSource, ReadableStream, WritableStream, DecompressionStream } from "js:globals";

async function cancelBranches(): Task<void> {
    const count = new Shared<Atomic<uint32>>(new Atomic<uint32>(0));
    let source = new ReadableStreamSource();
    const seen = copy(count);
    source.cancel = move(async (reason: string): Task<void> => {
        seen.value.store(seen.value.load() + 1);
    });
    const original = new ReadableStream(move(source));
    const branches = original.tee();
    const left = branches[0].cancel("left");
    const right = branches[1].cancel("right");
    await move(left);
    await move(right);
    if (count.value.load() !== 1) throw new Error("source was not cancelled once");
    if (original.locked()) throw new Error("tee stayed locked");
}

async function releaseWaitingReader(): Task<void> {
    const stream = new ReadableStream();
    const reader = stream.getReader();
    const pending = reader.read();
    reader.releaseLock();
    if (stream.locked()) throw new Error("reader stayed locked");
    let rejected = false;
    try { await move(pending); } catch (error) { rejected = true; }
    if (!rejected) throw new Error("waiting read did not reject");
}

async function truncatedGzip(): Task<void> {
    const decoder = new DecompressionStream("gzip");
    const reader = decoder.readable().getReader();
    const pending = reader.read();
    const writer = decoder.writable().getWriter();
    const bad: uint8[] = [31, 139];
    await writer.write(move(bad));
    let rejected = false;
    try { await writer.close(); } catch (error) { rejected = true; }
    if (!rejected) throw new Error("truncated gzip accepted");
    let readRejected = false;
    try { await move(pending); } catch (error) { readRejected = true; }
    if (!readRejected) throw new Error("truncated read did not fail");
    writer.releaseLock();
    reader.releaseLock();
}

async function reuseWriter(): Task<void> {
    const stream = new WritableStream();
    const writer = stream.getWriter();
    writer.releaseLock();
    const next = stream.getWriter();
    const bytes: uint8[] = [4, 5];
    await next.write(move(bytes));
    if (!stream.locked()) throw new Error("writer not locked");
    next.releaseLock();
    if (stream.locked()) throw new Error("writer stayed locked");
}

export async function main(): Task<void> {
    await cancelBranches();
    await releaseWaitingReader();
    await truncatedGzip();
    await reuseWriter();
}
