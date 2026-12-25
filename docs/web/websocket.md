# WebSocket

The [common WebSocket interface](https://github.com/tsoniclang/globals-js/blob/main/docs/web/websocket.md)
defines the constructors, snapshots, operations and subscriptions.

## Ownership and events

The loop keeps each active connection through its close, even if the caller
drops the handle. A Node socket in this provider family ends on drop.
Registration uses the same delivery handler and timer handle as timers and
observers. The first turn starts the connection task. The loop holds the
task until final close or shutdown. Final cleanup detaches every remaining
listener, including a listener holding its own WebSocket.

The facade stores the connection state, chosen protocol, listeners and
outstanding byte count. Listener handles use a weak removal path. Dispatch
takes a snapshot, unlocks and checks each subscription before calling it.
Detach a one-shot listener before its call. Releasing the listener during
its call defers release of its captures until return. Close all ordinary
registrations before delivering the close event. Each failing callback goes
to the program's uncaught error path. It cannot suppress a later listener.

## Opening and closing

Validate the absolute ws or wss URL and unique protocol tokens before
returning from the constructor. Use the [URL endpoint](url.md) for the
host, port, security and request target. Use the shared [connection](../network/design.md)
and HTTP upgrade with a fresh sixteen-byte key, Web Crypto and Base64.
Verify the response status, upgrade, connection token, accept value and
the selected protocol. No extension is negotiated. Preserve all bytes
beyond the handshake for the first frame.

An application close accepts 1000 and 3000 to 4999 with at most 123 UTF-8
bytes of reason. An unqualified close sends no status. A peer close has
either no body or a permitted status and a valid UTF-8 reason. Never put
1005, 1006 or 1015 on the wire. Answer peer close once and allow five
seconds for the peer to answer a local close, then close the shared
connection. Failure of the connection, including the handshake, produces
one error followed by one unclean close with 1006.

## Frames

Read a header before consuming the payload. Reject reserved bits, unknown
opcodes, masked server frames, nonminimal lengths, a continuation without
an unfinished message, a new message during a fragmented one and invalid
control frames with 1002. Control frames are final and at most 125 bytes.
Handle ping, pong and close between fragments. Check each message against
128 MiB across all its fragments before accepting the next payload.
Send 1009 for an overlong message. Allocate storage only as data arrives.
Join received parts once. Validate UTF-8 over the complete text or close
reason and send 1007 on failure.

Each client frame uses four fresh bytes from Web Crypto. The native
framing operation writes the header, mask and masked payload into a single
owned array with no per-byte calls across the language boundary. Deliver
it with one write. The writer preserves send order and counts payload
bytes until each write finishes. Send nothing after closing begins except
the close handshake itself.

## Checks

Run the installed common clients and a loopback peer for accepted and
refused handshakes, split text, interleaved control frames, invalid frames,
message limits, masked replies and transport failure. Check the native
frame against a direct byte loop, including the length boundaries.
