import {
    WebSocket, WebSocketMessage, WebSocketCloseEvent, ReadableStream, ReadableStreamSource, ReadableStreamDefaultController
} from "js:globals";

declare function argument(index: uint32): string;
declare function fixture(name: string): string;

function connect(mode: string, url: string, done: ReadableStreamDefaultController): void {
    const events = new Shared<Atomic<int32>>(new Atomic<int32>(0));
    const socket = new Shared<WebSocket>(new WebSocket(url, ["one", "two"]));
    const active = copy(socket);
    const opened = copy(events);
    socket.value.onOpen(move((): void => {
        if (active.value.protocol() !== "two" || active.value.extensions() !== "") throw new Error("wrong protocol");
        opened.value.store(1);
        if (mode === "timeout") active.value.close(3001, "done");
    }));
    const received = copy(events);
    socket.value.onMessage(move((message: WebSocketMessage): void => {
        if (received.value.load() !== 1 || !is<string>(message.data) || message.data !== "€") {
            throw new Error("unexpected message");
        }
        received.value.store(2);
    }));
    const failed = copy(events);
    socket.value.onError(move((error: Error): void => {
        const previous = mode === "refused" ? 0 : 1;
        failed.value.store(failed.value.load() === previous && error.message !== "" ? 3 : -1);
    }));
    const final = copy(events);
    const finish = copy(done);
    const last = copy(socket);
    socket.value.onClose(move((event: WebSocketCloseEvent): void => {
        const success = mode === "good";
        if (last.value.readyState() !== WebSocket.CLOSED || event.wasClean !== success ||
            event.code !== (success ? 1000 : 1006) || final.value.load() !== (success ? 2 : 3)) {
            finish.error("unexpected close or listener order");
            return;
        }
        final.value.store(4);
        finish.close();
    }));
}

export async function main(): Task<void> {
    const mode = argument(1);
    if (mode === "") return;
    const url = argument(2);
    let source = new ReadableStreamSource();
    source.start = move(async (controller: ReadableStreamDefaultController): Task<void> => {
        connect(mode, url, controller);
    });
    const stream = new ReadableStream(move(source));
    const reader = stream.getReader();
    const result = await reader.read();
    if (!result.done) throw new Error("expected closed");
    reader.releaseLock();
}
