import { WebSocket, WebSocketCloseEvent, console, setTimeout, setImmediate, setInterval, queueMicrotask } from "js:globals";
class Trace {
    readonly name: string;
    constructor(name: string) { this.name = name; }
    run(): void { console.log("bad " + this.name); }
    @drop end(this: mut<Trace>): void {
        try { console.log("released"); } catch {}
    }
}
export function main(): void {
    const a = new Trace("registered");
    const timer = setTimeout(move((): void => { a.run(); }), 4294967295);
    const alias = timer;
    alias.unref();
    if (timer.hasRef()) throw new Error("flags");
    timer.ref();
    timer.refresh();
    if (!alias.hasRef()) throw new Error("restore");
    const b = new Trace("cancelled");
    const other = setInterval(move((): void => { b.run(); }), 0);
    other.cancel();
    other.cancel();
    if (!other.cancelled() || other.hasRef()) throw new Error("cancel");
    setImmediate((): void => { console.log("immediate"); });
    queueMicrotask((): void => { console.log("microtask"); });
    const socket = new Shared<WebSocket>(new WebSocket("ws://127.0.0.1:0/"));
    const active = copy(socket);
    const last = new Trace("socket");
    socket.value.onClose(move((event: WebSocketCloseEvent): void => {
        if (active.value.readyState() === WebSocket.CLOSED) last.run();
    }));
    console.log("returned");
}
