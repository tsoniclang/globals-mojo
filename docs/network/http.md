# HTTP/1 messages

`http.ts` owns message order on a [connection](design.md#interfaces).
`headers.ts` and `framing.ts` are Tsonic modules. A parser consumes bytes
incrementally and retains its current position. It never converts a body
to text or rescans a growing prefix after each read. Unconsumed bytes
stay with the connection. A read waits only for input needed by the parser
or requested by the consumer. No native parser or callback is needed.

## Start lines and fields

Read a method token, request target and HTTP version for a request.
Read the version, three-digit status and reason for a response.
Accept a status line ending immediately after its three digits with
an empty reason. Node 26.13.1 accepts `HTTP/1.1 200` that way. Require
CRLF on every framing line, including an empty line. A CR at the split
between reads waits for its LF. Reject bare LF, NUL, forbidden controls,
invalid field names, whitespace before the colon and folded continuations.
The wire maps field bytes to characters one-to-one, including bytes
above 127. Reject an output character above 255. Share the ASCII token
predicate in `network/token.ts` with Fetch, WebSocket and both Node
providers. `headers.ts` re-exports it and owns trimming of optional
horizontal whitespace.
Strip only optional horizontal whitespace around a field value. Keep
original order, spelling and repeats for the caller. A case-insensitive
lookup for framing never rewrites that list. Account for bytes and
field count incrementally against the caller's limits. Keep the native
limits in one place in `framing.ts`. Bound the complete head, the
number of header fields and each chunk line. Apply the same limits
and incremental scanner on both sides of a connection. Count 16 KiB
per head including its CRLFs, 1,000 fields by default and 16 KiB per
chunk line. Use the same head limits for trailers. A service may specify
the field count. Zero disables that count alone. A limit violation fails
a client or gives 431 on the server. Never drop excess fields. Validate before
writing the start line or any field. Never accept CR or LF in a value.

Derive the framing and control fields in one pass over a head.
Retain that result with the parsed head. The service uses it for
Host, Expect, persistence and upgrade decisions without building
another field list. The public request still receives its own values.

## Framing

The Tsonic `Decoder` consumes an owned input at a time. Keep a byte
cursor and scan a split line once. `asciiRun(bytes, mark)` in
`framing.mojo` counts adjacent printable ASCII bytes up to a caller's
delimiter. It borrows a bounded slice on any thread, cannot fail and
keeps no state or aliases. Tsonic selects a colon while reading a
field name and handles controls, Latin-1, split runs, size accounting
and CRLF. Decode an ordinary contiguous part from its slice directly.
Only a split part or a conversion needs the reusable byte list.
Keep the name across a split. An empty value after a colon is still
a field. Reject a missing colon and validate names and values against
the same grammar for both split and contiguous fields. Deliver each head before reading
body framing. Expose the parser's buffered-byte test separately from
the test for a complete, persistent and reusable connection. Only the
former determines whether the server can read ahead. Parse the upgrade
token of Connection case-insensitively with the other tokens. A completed head changes the state to fixed length, unbounded
response, chunk size or complete. A chunk uses separate states for
size, payload, payload terminator and trailers. Transfer a complete
buffer directly for a body chunk. Copy only a requested subrange
with a spread of its slice so that the list reserves its full capacity.
Keep a failed state terminal. Read-ahead and repeated fields move with
the message. Validate the same field grammar before output.

1. Reject Transfer-Encoding together with Content-Length. Reject duplicate,
   signed, empty, nondecimal or overflowing lengths and invalid transfer
   coding order. A chunked coding is final and occurs once. Reject
   Transfer-Encoding on both requests and responses for HTTP/1.0.
   [RFC 9112 section 6.1](https://www.rfc-editor.org/rfc/rfc9112#section-6.1)
   requires faulty framing treatment even though Node 26.13.1 accepts
   a chunked HTTP/1.0 response.
2. Informational responses before the final response have no body.
   HEAD responses, 204 and 304 have no body. Their declared length
   describes the resource. Preserve that field without requiring or
   emitting data. For a request without data keep rejecting a nonzero
   length. A response to HTTP/1.0 retains the HTTP/1.1 status line but
   uses a known length or close instead of chunked framing. A successful CONNECT or
   accepted 101 leaves HTTP framing at the empty line. Hand over all
   following bytes in order even when received in that same read.
3. An exact length requires that many bytes. A missing length and transfer
   coding gives an empty request. A response framed by connection close
   cannot return its socket to a pool.
4. Read an unsigned hexadecimal chunk length and any valid extension,
   then the exact data and CRLF. Check overflow before advancing. Zero
   starts trailers and their terminating empty line. Apply the same field
   rules and reject fields that could change framing. Preserve repeated
   trailers in order.
5. A transport end inside any unfinished fixed header, chunk or body
   is a failure. An aborted or malformed message leaves no reusable
   connection. A completed body leaves the next response untouched.

Serialize outgoing messages in order. Backpressure stops the body producer
until the current bytes have been accepted. `write.ts` owns a single
`Payload` for the remaining byte count, chunk framing and final
trailer block. Fetch uses it in the upload loop. Node advances the
same state on each explicit write or end. Reject a trailer that
changes framing. Only chunked output can emit trailers. An empty piece
cannot terminate a chunked body. Test exact, excessive and incomplete
lengths and parse the emitted trailer bytes through the shared decoder.
Never write a second response
over a previous unfinished one. Enforce the promised length and emit one
final chunk and trailer block when chunking. A dropped body must release
the connection or finish draining it under the owning service's explicit
reuse policy. An early final answer coexists with the upload until
the response ends. An unfinished or failed upload then prevents reuse.
[HTTP clients](design.md#http-clients) defines the handoff, pool ownership
and delivery of informational responses.

The response writer accepts typed defaults for the version, date,
persistence, idle interval and exact body size when known. The
defaults belong to the wire, separate from the fields the program
set. Supply them only when the message permits it. Emit fixed names
and known values directly. Preserve all checks on caller-supplied
names, values, conflicting lengths and transfer codings. Count the
generated fields and bytes against the same limits. Reserve the list
of text parts for the given fields, at most five generated fields
and the delimiters. Join once at the measured size. Use the bytes
directly for ASCII. For Latin-1 above 127 reserve one byte per
character for conversion.

## Exchange

`write.ts` validates both start lines and the entire ordered set of
fields before sending. For a streaming request without a declared
length or coding it chooses chunked output. Preserve the length of an
empty request. Enable TCP_NODELAY for HTTP on TCP before the first
head, as Node does. A complete chunk, including its size and both
CRLFs, uses one buffer and one call to the connection to avoid
separate writes and delayed acknowledgement stalls. Form that list
by spreading the prefix and payload. The append reserves room for
the final CRLF with the payload. For a fixed length, pass each data
buffer directly to the connection. A continued
upload uses the same connection without holding a guard across a wait.

`http.ts` owns the task of writing the request and delivery of
informational heads. Deliver provisional heads to the service as they
arrive before asking for more bytes. The default entry ignores them.
The producer and reader share one small record for the final-head
decision and the outcome of the upload. The writer does not own the
response or its own task. A producer failure before the final head
wakes the blocked reader by aborting the transport. Preserve the
producer’s original failure.

`body.ts` owns the decoder, the remaining producer task and the
connection until completion, abort or transfer. Move the producer out
of the state before releasing it. Never release application code while
holding a guard. Only one body read may be outstanding. A cancelled
read aborts its exchange. Read the trailers after a complete body.
An upgrading caller takes the connection and read-ahead exactly once.
Only a complete response, complete upload and agreement on persistence
make a connection eligible for reuse. A caller can retain a connection
for its pool. Once the response is complete, close an ineligible
connection immediately. Release the upload and submit a final TLS
alert only when output remains intact. Never wait for the peer,
including when the upload is unfinished or a write would block.
Transport errors at this point cannot invalidate the completed body.
Dropping an unread body aborts the exchange and releases its producer.
Report any failure during automatic release through the same private
`subscriptions/report` operation used by a dropped stream reader. An
explicit abort leaves no remaining body bytes available to the caller.

## Tests

For each fixture split the message at every byte offset, including zero
and the end, and also deliver one byte at a time. Compare the same status,
ordered fields, chunks joined to body bytes, trailers and read-ahead.
Include a pipelined pair, informational responses and upgrades with
bytes in the same segment. Repeat for malformed lengths, duplicate
framing, bare LF, whitespace before a colon, folding, bad chunks and
premature EOF. Verify no subsequent message is delivered after a failure.

Test the installed exchange against loopback servers. An early 200
echoes 1 MiB. A 413 with a short body ends promptly with a 100 MiB
producer outstanding. A failed output following the head must leave
the response body readable. Check cancellation, close and the release
of the owned producer on all paths. With the peer silent and open
after its response, deliver the last bytes and EOF in under 100 ms.
Send 100 requests to a local TLS 1.3 server. Check that an old alias
cannot close a restored connection and count actual transports used.
Check the first-byte counter for no reply and for a partial reply.
A readable or closed descriptor must not enter the idle pool.
