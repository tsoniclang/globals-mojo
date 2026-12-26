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
| `turns.ts` | Order the operations waiting for one direction and observe cancellation |
| `connection.ts` | Transport, ordered writes, close and abort |
| `context.ts`, `context.mojo`, `context.rules.json` | OpenSSL contexts, protocol bounds, trust and credentials |
| `selection.mojo` | ClientHello suspension, chosen context and ALPN callbacks |
| `tls.ts`, `tls.mojo`, `tls.rules.json` | TLS settings, handshake, records and shutdown |
| `openssl.mojo` | Versioned OpenSSL access shared with crypto |
| `http.ts` | Request and response ordering, informational heads and the upload task |
| `body.ts` | Consumption, trailers, upgrade and eligibility for keep-alive |
| `write.ts` | Outgoing HTTP/1 head and body framing |
| `headers.ts` | Request and response lines, headers and trailers |
| `token.ts` | ASCII token predicate for the two providers and node-js |
| `pool.ts`, `pool.mojo`, `pool.rules.json` | Idle pairs, limits, expiry and handoff |
| `framing.ts`, `framing.mojo`, `framing.rules.json` | Content length, chunks, end of body and byte runs |
| `__init__.mojo` | Native package boundary |

A new `Connection()` owns no operating system resources. The handle is
explicitly Copyable. Each connection and its pending operations share
one `Channel`. Keep the mutex of the link in the channel itself.
Copy the channel once for each operation that must outlive the method
call. Independent signals used for cancellation and TLS shutdown
retain their own lifetimes. Read the socket and secure session together
under one lock and release that lock before waiting.

Keep a copy for cancellation
before opening the connection. The method
`connect(host: string, port: uint16, tls: TlsOptions | null): Task<void>`
starts a lookup, TCP connection and optional TLS session. An overload
takes a pending address list, TLS options and the address attempt limit
in milliseconds. A fourth input can supply a local `NativeAddress` to
bind on each attempt before connecting. Node supplies its family-filtered
resolution. All forms use the same address attempts and cancellation. The
[shared socket rules](socket.md) own attempt and close limits. The public
operation validates a wider port once before converting. An accepted
socket can enter the same connected state directly. TLS options include
verification name, trust policy and offered ALPN protocols.

`read(count: uint32): Task<uint8[] | null>` returns null at end.
`write(data: owned<uint8[]>): Task<void>` writes every byte under
backpressure. `end(): Task<void>` joins that queue behind prior writes,
sends the TLS close alert when present and shuts down only output.
The peer may continue to send data. A cancelled half-close aborts the
transport. `close(): Task<void>` finishes an orderly shutdown. `abort()`
invalidates any pending lookup, TCP connect, handshake or I/O and
interrupts both directions. Dropping the last holder closes its socket
even during a handshake. No pending operation or handler owns that
last holder by a cycle.
A service dropping a completed session can call `finishNow(): void`.
On intact, idle output this makes one nonblocking attempt at the TLS
close alert. It never registers a wait or retains the socket. With
an outstanding write, retired output or failed handshake, abort directly.

## Idle transports

`bytesRead(): uint64` counts plaintext bytes yielded by this connection,
before parsing or user callbacks. The count starts at zero for each
lease and survives failure. A failed exchange which advanced the
count saw part of a response, including any informational answer.
The caller decides whether retry is permitted. It cannot replay after
any such byte. `bytesWritten(): uint64` counts plaintext bytes accepted
into the output queue, excluding TLS framing. A new lease starts both
counts at zero. Check a local bind, a write followed immediately by
`end` and a reply sent after the peer observes end of input.

`idle(): boolean` checks for a connected transport without an active
reader or writer, retired output, a [pending TLS record](tls.md),
or [a readable descriptor](socket.md). It cannot guarantee that an
idle peer will remain open after the check.

Only after a completed reusable exchange may a pool call
`detach(): Idle | null`. It checks `idle` and invalidates every alias
before returning the pair of `socket: NativeSocket` and
`session: NativeSession | null`. A failed check closes the connection
and returns null. No other operation can start between the check
and handoff on this thread. Store the idle pair on this thread.
`Connection.restore(idle: owned<Idle>): Connection` gives the pair
a fresh local reader and writer without a handshake. Check for stale
input again before sending the next request. End a stale connection
without consuming or echoing that input.

`network/pool` owns that handoff for both Fetch and HTTP agents.
Each `NativePool` identifies one store of idle socket and optional TLS
session pairs on its loop. `NativeIdle` identifies the socket in one
pair. Both handles are implicitly copyable and cannot cross threads.
Storage operations inspect or transfer these references, cancel waits
and close discarded descriptors through the infallible socket close
operation. They do not load a library, invoke application code or fail.
No operation retains a borrowed key. The caller supplies the key for
an equivalent peer and policy. Check it by exact equality. No other
store can supply the next pair, even with the same key.

Creation fixes the maximum per key, maximum overall, expiry interval,
checkout order and eviction rule. Store entries in arrival order, so
the oldest also expires first. On checkout and admission remove expired
pairs before counting. Fetch takes the newest and evicts the oldest.
An HTTP agent selects newest or oldest and closes an arriving socket
that exceeds its idle limit. Zero lifetime disables expiry. Otherwise
use one loop timer for the oldest deadline in the store. Shutdown clears
the remaining entries. Clearing a live pool does not invalidate its
configuration. Keep active connections and queues out of this store.
An agent reserving a new connection under a total socket limit first
tries checkout for its key. If it must create a transport, `makeRoom`
leaves space for its active and reserved slots, expiring the oldest
idle pairs first. This avoids both exceeding the limit and blocking a
different host forever behind an idle socket.
The native test `test/native/pool.mojo` checks both policies, key
isolation, both limits, expiry, explicit clear and loop shutdown.
Check checkout order separately from capacity and expiry, retaining the
same loop for the shutdown check.

## HTTP clients

`Header(name: string, value: string)` is an ordered field. Preserve
repeated pairs. The request constructor takes `method: string`,
`target: string`, `headers: owned<Header[]>` and
`body: owned<AsyncSequence<uint8[]> | null>`. The private entry
`request(connection: Connection, request: owned<Request>): Task<Response>`
returns as soon as the final head arrives. A response supplies
`status: uint32`, `reason: string`, `headers: Header[]` and a movable
`body` with `read(): Task<uint8[] | null>`, `abort(): void` and
`trailers(): Header[]` after the end.

Body writing can still be in progress while the head or response body
is read. The exchange owns that task and the input sequence. A final
head allows the upload to continue while its response body arrives,
including an echo service which needs the complete request. Before
the final head an upload failure fails the exchange. Afterwards a
failed output retires that direction only. Read the response to its
end. At response completion retire any unfinished output, drop its
task and close the connection. An abandoned response aborts everything.
Retired output never writes a further byte, including a TLS alert or
KeyUpdate after an incomplete record. Do not return that connection
to a pool. Node’s public HTTP writer retains its own explicit end.

Informational answers such as 100 and 103 precede the final response.
The head reader supplies each one to the service before advancing.
Node emits `continue` for 100 and `information` for each informational
head other than 101. Fetch ignores them. The 101 upgrade hands the
connection and already received bytes to the new protocol. Fetch owns
redirects and abort delivery. WebSocket owns its frames.

Only a completely read body with both peers allowing reuse and no
unconsumed bytes is eligible to return to a pool. Otherwise
`finishNow(): void` ends that connection without waiting.
Use the [HTTP close rules](http.md#exchange) at this boundary. The Agent or fetch service owns any pool. A server uses
the same [framing rules](http.md) as the client. HTTP/2 and raw DNS
belong to node-mojo alone.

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

Use the private `events/wake` signal operations for suspension and
`streams/wait` for waiting lists. Queue competing
calls in arrival order. A successful, failed or cancelled operation removes
its place and wakes its successor. Store the active ticket number
directly in each direction. Allocate tickets and pending signals only
for competing callers. Cancellation removes the caller from either
position and leaves the other callers in order. DNS and selector tasks signal their completion in a
finally block. Register one signal with the abort list before starting
the observer. Completion wakes that signal directly. A wake cannot fail
and does not require copying or finishing a result. Abort releases the task, including a pending worker result.
No task owns itself through the control block.

`turns.ts` races a bounded operation against one sleep of the same loop.
The first completion or failure on that thread stores its index and wakes
one signal. Await it and drop the other task. This cancels its registrations,
including a timer which did not expire. No callback owns the connection.
The outer connection operation owns any final abort of the transport.

A TLS operation can need both directions. After a native step release all
loans, flush any pending output in order and acquire ciphertext only when
needed. Recheck the input generation after waiting for another reader.
One delivered record can wake more than one pending operation. No read
holds the output direction while it awaits the peer. An interrupted
partial write invalidates the output direction. An ordinary write
failure aborts the connection. An HTTP upload failure retires output
first and lets the exchange decide whether input may continue. A
retired output is terminal, including for TLS protocol writes.

## Platform boundary

The Linux x86-64 host supplies libc. OpenSSL is loaded only on demand.
Every system error retains its structured code. The system module
`src/system/errno.mojo` sits below both network and console. It owns
`errno`, `clear_errno`, `describe` and `failure(call, code)`.
Read and clear the calling thread’s error through `std.ffi.get_errno`
and `std.ffi.set_errno`. For `strerror`, the C result is a pointer to
bytes as in the standard library. Keep that declaration in this module
only. The Node native suite links all three packages together.
Use the common conversions from `src/text/cstring.mojo`. Pass a span
of a caller-owned buffer to `c_string` to keep the loan through conversion.
Use `copied` only for a valid, non-null external pointer to terminated text.
The saved number belongs to the calling thread. Capture it before
allocation, conversion or cleanup. A message begins with the symbolic
name and a colon. File-specific path context belongs to node-mojo.
These helpers never load OpenSSL or start a socket. Keep the optional
facility's name in any library or symbol error. No loader decision
changes the API of a service which does not need it.

`OpenSSL` starts with two empty slots. Its `crypto()` and `tls()` methods
lend their respective handles under the [provider rules](tls.md).
The first request for either library opens libcrypto. Call
[`OPENSSL_init_crypto`](https://docs.openssl.org/3.0/man3/OPENSSL_init_crypto/)
with `OPENSSL_INIT_NO_ATEXIT` before exposing the handle or opening libssl.
A worker may be active when the program returns. No process exit handler
may release OpenSSL globals while the worker uses them. Leave those
globals to process exit. An embedding application that initializes OpenSSL
first must arrange this lifetime itself. A crypto request alone leaves
libssl unopened. Each owner keeps the borrowed handle alive for
the whole operation, including final release. A worker opens its own
handles. A TLS context or session can retain a resolved call using
`symbol[F](library, name)` in `openssl.mojo`. F is the C ABI function
type of the named symbol. The containing owner must retain the loader
until the last call, including closure. A missing symbol fails before
acquiring any resource whose cleanup would need it.
The two providers use this same module and the same thread
error discipline. Resolve operations first. Call `clear_errors(crypto)`
before starting an operation. On failure call `take_error(crypto)` on
the same thread to take its first error code and empty the queue. TLS
classifies its return with SSL_get_error first. Never include a native
decryption error in the public failure.

`test/native/openssl.mojo` checks the lazy load order, version,
reuse, symbol errors and the empty queue following an error.
The installed shutdown client starts a derivation or key generation
and returns with the task unawaited. Repeat each exit one hundred times
and require status zero and no program output.

- [Addresses and descriptors](socket.md)
- [Secure connections](tls.md)
- [HTTP/1](http.md)

The common clients check fetch, WebSocket, DNS, TCP, UDP, TLS and HTTP.
`test/network/socket.mojo` checks readiness, cancellation and descriptor
reuse. `test/network/tls.mojo` checks the native session.
`test/network/peers.mjs` creates local certificate fixtures and compares
connections with the OpenSSL tools and Node. It starts no remote service.
`test/network/check.mjs` takes an isolated copy of the provider. Only
that copy re-exports the private modules used by an installed test.
`test/network/peer.ts` uses its native companion and rules for command
arguments and the current run’s local certificate fixtures. It uses the
same socket delay as the implementation.
The same executable serves and connects. All runs have time and output
limits. The Tsonic
client `test/network/framing.ts` checks every byte boundary of HTTP/1
messages without relying on segmentation by the kernel. The installed
`test/network/exchange.ts` with its companion module for the arguments
runs against the local servers of `test/network/exchange.mjs`.

### Files of network

- `src/network/__init__.mojo`
- `src/network/address.mojo`
- `src/network/address.rules.json`
- `src/network/address.ts`
- `src/network/body.ts`
- `src/network/connection.ts`
- `src/network/context.mojo`
- `src/network/context.rules.json`
- `src/network/context.ts`
- `src/network/framing.mojo`
- `src/network/framing.rules.json`
- `src/network/framing.ts`
- `src/network/headers.ts`
- `src/network/http.ts`
- `src/network/openssl.mojo`
- `src/network/pool.mojo`
- `src/network/pool.rules.json`
- `src/network/pool.ts`
- `src/network/selection.mojo`
- `src/network/socket.mojo`
- `src/network/socket.rules.json`
- `src/network/socket.ts`
- `src/network/tls.mojo`
- `src/network/tls.rules.json`
- `src/network/tls.ts`
- `src/network/token.ts`
- `src/network/turns.ts`
- `src/network/write.ts`
