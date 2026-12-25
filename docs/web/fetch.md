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
implicitly copied Blob or File keep its bytes. A slice keeps the same list
and a new offset and count. Tsonic clamps both bounds relative to the
current range, validates the media type and converts text. Each call to
obtain mutable bytes returns an independent list. Constructors never
retain a borrowed slice. Native code receives only a validated range.

## Body lifetime

A request and every copy share one slot. A response owns its slot. The
slot begins empty or holding a stream, with no reader. A transfer takes
the stream once. Whole-body reads, iteration and cancellation make further
consumption fail with `ERR_BODY_USED`. Only a chunk reader can continue
a sequence of chunk reads. A clone before first use installs one branch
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

## Checks

Test independent header snapshots, duplicate cookies, insertion order,
blob slices within slices, identity of the backing list, form copying,
multipart bytes against Node after replacing the generated
boundary, quoted names containing semicolons and line endings, aliases
sharing a consumed request, refusal of a late clone, dropping one clone,
early release and explicit cancellation.
