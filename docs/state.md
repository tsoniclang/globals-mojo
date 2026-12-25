# Implementation status

[The public contract and phases](HLD.md#4-coverage) set the scope. No
operation has a confirmed platform exclusion.

## Available code and evidence

Phase A supplies console, Math, Number, non-locale Date operations, URL,
URLSearchParams, URI and core operations. The package also supplies
TextEncoder, byte and text helpers, and performance measurements. The
checked scope covers 226 signatures and members of `js:globals`.

The installed runner exercises the public entry point through the Mojo
command. It builds 67 shared clients. Of these, 26 run and match their
controls. The [pending list](../test/pending.json) names each of the
other 41 clients and its exact unresolved operations. A failure for a
different reason fails the run.

The native suite checks output, closed pipes, math, dates, local time,
the performance timeline and both directions of ICU domain conversion.
ICU 74 and 78 agree on the native cases. The portable suite compares
the URL parser, setters, queries, codecs, number parsing, URI and base64
operations with Node. Its JavaScript host files supply only the declared
native operations. The installed cases check the real Mojo links too.

## Remaining groups

Phase B supplies the remaining text and performance operations,
structured clone, timers, events, abort, crypto, streams, fetch and
WebSocket. Intl and locale formatting follow the common clients and site
generator. Until then, the zone label in the Date text is the system
abbreviation as described in [Date](lld/date.md).
