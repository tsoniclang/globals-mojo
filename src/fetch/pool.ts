import { Connection, Idle } from "../network/connection";
import type { NativeSocket } from "../network/socket";
import type { NativeSession } from "../network/tls";

declare class NativeIdle implements ImplicitlyCopyable {
    private constructor();
}

declare function takeIdle(key: string): NativeIdle | null;
declare function saveIdle(key: string, socket: NativeSocket, session: owned<NativeSession | null>): void;
declare function idleSocket(pair: NativeIdle): NativeSocket;
declare function idleSession(pair: NativeIdle): NativeSession | null;

export function checkout(key: string): Connection | null {
    while (true) {
        const pair = takeIdle(key);
        if (pair === null) return null;
        const connection = Connection.restore(new Idle(idleSocket(pair), idleSession(pair)));
        if (connection.idle()) return move(connection);
        connection.abort();
    }
}

export function store(key: string, connection: Connection): void {
    const pair = connection.detach();
    if (pair !== null) saveIdle(key, pair.socket, pair.session);
}
