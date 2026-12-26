# Implementation status

[The public contract](HLD.md) sets the scope. All public operations have implementations.
No operation has a confirmed platform exclusion.

Outside ASCII, programs cannot rely on identical `TextEncoder.encodeInto().read` counts or `URLSearchParams.sort()` key order across targets. See [platform differences](differences.md).

## Implemented

Console, math, number parsing, Intl, Date, URL,
URLSearchParams, URI, base64, clone, TextEncoder, TextDecoder, byte and text helpers,
performance measurements and observers, events, abort signals, timers, byte streams,
blobs, forms, headers, request and response bodies, Fetch, WebSocket and Web Crypto are available.
The installed contract checks all 1,118 signatures and members in the two export
modules. The [test procedure](design.md#6-tests) runs all 122 shared
clients and checks calls and uses of every one of the 999 public
declarations. A missing signature, a failing client or an unused
declaration fails the run.

Native tests cover output, closed pipes, math, number conversion, dates,
local time, the performance timeline and both directions of ICU domain
conversion. They also check blob storage and lazy OpenSSL loading. Installed Mojo clients exercise calendar boundaries, UTF-8 counts and
ordering, numeric operations, linked cancellation, zero and long
timers, reentrant cancellation, stream locks, tee cancellation, truncated
gzip, request cloning, multipart bytes against Node, split input in all four supported encodings and release when the program ends. The installed conversion client checks URI and Base64 with Node.
Fetch checks cover cancellation, redirects, data URLs, integrity, compressed bodies,
connection reuse and retry after a lost connection.
Intl checks include emoji offsets, decimal duration sums, number ranges, list parts and locale labels.
Observer checks cover buffered marks, reentrant delivery, resuming after
disconnect and a failure before another listener in the same turn.
The crypto clients run 87 published examples and compare fresh signatures
and key agreement with Node.
Portable probes compare URL parsing, setters, search parameters and
codecs with independent controls.

WebSocket checks use local HTTP and TLS peers. They cover frame
boundaries, fragments, control messages, masks, message limits, failed
handshakes and listener lifetime through close or program exit.
