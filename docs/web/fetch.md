# Fetch and bodies

The [common fetch contract](https://github.com/tsoniclang/globals-js/blob/main/docs/web/fetch.md)
specifies the public overloads, field order and error messages. The provider
implements those operations in Tsonic. Network operations use the
[shared transport](../network/design.md).

## Modules

The public entry is `fetch.ts`. These files belong to `src/fetch`.

| File | Purpose |
| --- | --- |
| model, validation | The pinned records of entries and options, validation and encoding |
| handles | The private typed input for preparing a request, form or blob |
| blob | Storage of immutable bytes, ranges and owned copies |
| headers | Validation, ordered fields, cookie entries and snapshots |
| entities | Exports the header and blob classes used by the model |
| formdata | Ordered form entries and type-preserving snapshots |
| multipart | Encoding and decoding a multipart body and URL-encoded form input |
| body | The shared body state, one consumer or two new branches on clone |
| client | Exchanges, redirects, response lifetime and integrity checking |
| content | Decode content codings and verify integrity with Web Crypto |
| pool | Per-thread Fetch settings for the shared idle store |
| data | Media type and payload of a data URL |
| request | URL and settings, default headers, signal and request body |
| response | Status, headers and response body |

## Entities

`Headers` and `FormData` each own an ordered list under a shared mutex.
Explicit copies share mutations. Constructing a new header list from an
existing one takes a snapshot. Callbacks iterate a snapshot after unlocking.
Header names are nonempty ASCII tokens. The token predicate and the
trimming of horizontal whitespace come from `network/headers.ts`. Normalize names to lowercase and
trim horizontal whitespace around a value. Reject NUL, CR and LF within a
value. Keep names sorted. Join duplicates with a comma and space. The Cookie
header uses a semicolon and space. Keep each Set-Cookie entry separate
in insertion order for iteration.
Setting a form field substitutes at the first matching position and removes
later duplicates. Text stays separate from files. A binary form field
retains an immutable blob and its effective name until serialization.

`blob.mojo` owns an immutable list through an `ArcPointer`. This lets an
implicitly copied Blob or File keep its bytes. The public slice constructor copies borrowed bytes once. Text encoding and
whole-body conversion transfer their owned lists into the same backing
store. A slice keeps the same list
and a new offset and count. Tsonic clamps both bounds relative to the
current range, validates the media type and converts text. Each call to
obtain mutable bytes returns an independent list. Constructors never
retain a borrowed slice. Native code receives only a validated range.

## Body lifetime

A request and every copy share one slot. A response owns its slot. The
slot begins empty or holding a stream, with no reader. A transfer takes
the stream once. Whole-body reads, iteration and cancellation make further
consumption fail with `ERR_BODY_USED`. Only a chunk reader can continue
a sequence of chunk reads. A read of an absent body still starts the
consumer. A query for a missing stream via `body()` or `values()` returns
null without starting a consumer. Constructing a Request from another
transfers an inherited body after validation. An explicit replacement
leaves the source untouched. A clone before first use installs one branch
of a tee in the original slot and the other in a new slot. The tee holds
weak references to its branches. Releasing an unread branch does not
block the remaining reader. No callback or suspension holds a
slot guard. A transferred stream carries any live response lease through
the last pending read.

A whole-body read moves one complete chunk directly. For several
chunks, keep the parts until the stream ends and call `text/join` once.
Multipart serialization joins the boundary, headers, byte bodies and
line endings in one pass after choosing a collision-free boundary.

A multipart name and file name are UTF-8. Encode quotes and line breaks
as percent escapes and normalize line endings of text fields to CRLF.
Keep binary contents unchanged. A new boundary must not occur in the
payload. Parsing preserves field order and names. Empty data, absence
of data and a stream whose first read ends are distinct cases.

## Fetch

Use the six overloads of `fetch.ts` to prepare a request. A request
without overrides shares the original body slot. The request owns its
abort signal and the slot may be consumed once. Apply request validation
before the first exchange. The effective method for `no-cors` must be
GET, HEAD or POST. Keep the empty referrer and the default `about:client`.
Parse an explicit nonempty referrer as a URL and save the serialized
value. An inherited referrer and its policy survive construction without
request overrides. Applying request overrides resets both defaults before
applying the explicit fields. A locally answered data URL consumes the
request body slot without reading the upload. A fragment never goes on the wire or into a
response URL. For data URLs, split the media type at the first comma,
percent-decode the payload as bytes and apply forgiving Base64 only
when the final parameter requests it. Other supported schemes are HTTP
and HTTPS.

The private Fetch exchange in `fetch/client.ts` calls
[network/http](../network/http.md) for each HTTP request. That layer
owns the wire, duplex upload, response framing and early response.
Use the [URL endpoint](url.md#network-endpoint) for each request. Use
system trust and check the URL host on HTTPS. Register the abort
callback before connection setup. It captures only a connection,
so the signal cannot retain itself through the callback. Keep the
subscription through a read and its outcome. Prefer the signal's
reason to a socket error after cancellation.

After the response headers arrive, transfer the connection and
subscription to the lifetime of the existing readable stream. The
reader owns the response body. Close the subscription and release
the connection on completion, failure, cancellation or final release.
A pending read keeps the lease. Clones use the ordinary tee. No stream
for HEAD, 204, 205 or 304. A response to an explicit manual redirect
retains its body.

Follow at most twenty redirects. Resolve Location against the previous
URL, remove credentials on an origin change and refuse credentials in
a redirect URL. A 303 changes methods other than GET and HEAD to GET.
A 301 or 302 does so for POST. Clear the body and its headers on that
change. A redirect preserving a body needs a replayable input. Reject
a second send of a one-shot stream. A replayable body owns one
shared byte array. Each send reads it from the start and copies at most
64 KiB into the next chunk. Borrowed request construction copies a byte
input while the Fetch overloads that own the options can transfer it. Apply content codings in reverse
order before integrity verification and body delivery. Advertise
`gzip, deflate` by default. Accept Brotli when a server sends it.
Only then load `libbrotlidec.so.1`. Name the library on failure.
Decoding advances with the reader. An empty encoded response is empty.
After the first payload byte require a complete encoding. Decode all
gzip members in sequence and stop at a zero byte between members.
Node 26.13.1 can instead return the decoded prefix of a truncated body.
For HTTP deflate select zlib framing when the first byte has compression method
eight in its low four bits, otherwise use raw deflate. Each decoding
stage produces at most 64 KiB per pull. A continuous stream has no
cumulative array limit. A request for the whole body must fit an array.
If the request includes integrity metadata, select the strongest supported
digest named there. Require a match with a digest of that strength before
returning a new unread response over the decoded bytes.

### Reuse after a complete response

`fetch/pool.mojo` holds one [idle store](../network/design.md#idle-transports)
per thread. Its getter returns a reference to this state on the program
thread without any fallible operation, callback or external access.
`fetch/pool.ts` passes it to the shared checkout and store operations.
Each thread owns a bounded set of idle socket and optional TLS session
pairs keyed by scheme, host and port. Admit a pair only on normal
completion if `Body.reusable()` is true. Remove the most recent pair
on checkout. The network layer restores it as a fresh connection with
fresh queues. Discard a pair with any buffered input, a closing peer
or a pending socket event. Never return aborted or unread exchanges.
Expire idle pairs after four seconds. Keep at most eight per key and
sixty-four in total, evicting the oldest. Thread shutdown releases
the store and its timer never delays exit.

After failure of a reused connection before the first answer byte,
retry once on a fresh connection only for GET, HEAD, OPTIONS, PUT or
DELETE with an absent or replayable body. Cancellation ends the
exchange without retry. Check one hundred sequential requests over
one TLS connection, peer closure between exchanges and no repeated POST.

## Checks

The common live client completes reads or explicitly aborts pending
operations. In the shared client `fetch/ownership.ts`, compare absent body reads and
stream queries, transfer and clone, referrer parsing, mode validation
and Blob storage with the common JavaScript provider.
In `test/platform/release.ts`, use the same HTTP peer to check
release before headers, a dropped pending body read, an unused values
sequence and the last owner of a reader without explicit cancellation.
The peer confirms that those connections closed.

Test independent header snapshots, duplicate cookies, insertion order,
blob slices within slices, identity of the backing list, form copying,
multipart bytes against Node after replacing the generated
boundary, quoted names containing semicolons and line endings, aliases
sharing a consumed request, refusal of a late clone, dropping one clone,
early release and explicit cancellation.

### Files of fetch

- `src/fetch.ts`
- `src/fetch/__init__.mojo`
- `src/fetch/blob.mojo`
- `src/fetch/blob.rules.json`
- `src/fetch/blob.ts`
- `src/fetch/body.ts`
- `src/fetch/client.ts`
- `src/fetch/content.ts`
- `src/fetch/data.ts`
- `src/fetch/entities.ts`
- `src/fetch/formdata.ts`
- `src/fetch/handles.ts`
- `src/fetch/headers.ts`
- `src/fetch/model.ts`
- `src/fetch/multipart.ts`
- `src/fetch/pool.mojo`
- `src/fetch/pool.rules.json`
- `src/fetch/pool.ts`
- `src/fetch/request.ts`
- `src/fetch/response.ts`
- `src/fetch/validation.ts`
