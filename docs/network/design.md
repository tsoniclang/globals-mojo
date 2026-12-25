# Shared transport

This layer belongs to globals-mojo. Both providers import it by relative
path. Node-mojo pins precisely these sources in its form. Changes and
native tests belong here. There is no dependency on either public family.
Neither package uses the other at run time.

## Interfaces

| Module in `src/network` | Responsibility |
| --- | --- |
| `address.ts`, `address.mojo`, `address.rules.json` | Address records, numeric addresses, forward and reverse lookup |
| `socket.ts`, `socket.mojo`, `socket.rules.json` | Descriptor, ownership, native operations, readiness and socket options |
| `connection.ts` | Transport, ordered writes, close and abort |
| `tls.ts`, `tls.mojo`, `tls.rules.json` | TLS settings, handshake, records and shutdown |
| `openssl.mojo` | Versioned OpenSSL access shared with crypto |
| `http.ts` | Request, response, body stream, upgrade and keep-alive |
| `headers.ts` | Request and response lines, headers and trailers |
| `framing.ts` | Content length, chunks and end of body |
| `__init__.mojo` | Native package boundary |

`connect(host: string, port: uint32, tls: TlsOptions | null)` gives a
`Task<Connection>`. A connection can also start with a connected or
accepted socket. The optional TLS settings include the verification name,
trust policy and offered ALPN protocols. The constructor starts no work.
`read(count: uint32)` gives `Task<uint8[] | null>`, null at end.
`write(data: owned<uint8[]>)` and `close()` give `Task<void>`. `abort()`
interrupts both directions. The owner keeps an abort handle during a
connect or handshake so a cancelled request can release its socket.

`request(connection: Connection, request: Request)` gives
`Task<Response>`. A request specifies method, target, ordered header
pairs and an optional streaming body. A response preserves the numeric
status, reason, repeated header pairs, trailers and body stream. A successful
upgrade transfers the connection and the bytes already read past the
headers. Fetch owns redirects and the handling of its AbortSignal.
WebSocket owns its frames. The Node modules own their events, agents,
server and client objects. HTTP/2 and raw DNS belong to node-mojo alone.

## Loop and lifetime

The [runtime loop](https://github.com/tsoniclang/tsonic-mojo/blob/main/docs/design/lld/05-tasks-and-threads.md#9-results-from-other-threads)
owns task frames, readiness registration, timers, worker threads and
wake-ups. All protocol code runs on the thread of the initiating loop.
There is no library poller. A native operation either returns the result
of a nonblocking call, tells Tsonic to wait, or reports the saved error.
Never call the program from a native socket operation. Validate inputs
in the task when the result is a task. A borrowed slice ends with the
current call. A wait retains owned bytes, addresses and protocol state.

There is one reader and one writer at the descriptor. Serialize competing
operations before registering a wait. Each direction registers at most
one `loop.readable(fd)` or `loop.writable(fd)` and retries the operation
after the wait. Readiness also includes hangup and error. A local Signal
wakes other waiters. Remove each wait on completion, cancellation or error.
A deferred worker result uses the loop's own sender. No borrowed address
crosses threads. The last close releases the descriptor once, after the
last wait has ended or been cancelled. Abort rejects queued operations,
shuts down the socket and cancels outstanding work. Never reuse an fd
while an old task could still touch it. A failed connect, dropped accept
or failed TLS initialization owns its partial state until it is released.

## Platform boundary

The Linux x86-64 host supplies libc. OpenSSL is loaded only on demand.
Every system error retains its structured code. Keep the optional
facility's name in any library or symbol error. No loader decision
changes the API of a service which does not need it.

- [Addresses and descriptors](socket.md)
- [Secure connections](tls.md)
- [HTTP/1](http.md)

The common clients check fetch, WebSocket, DNS, TCP, UDP, TLS and HTTP.
`test/network/socket.mojo` checks readiness, cancellation and descriptor
reuse. `test/network/tls.mojo` checks the native session. The Tsonic
client `test/network/framing.ts` checks every byte boundary of HTTP/1
messages without relying on segmentation by the kernel.
