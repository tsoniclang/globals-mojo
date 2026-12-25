# Implementation status

[The public contract](HLD.md) sets the scope. The implementation is
in progress. No operation has a confirmed platform exclusion.

## Implemented

Console, math, number parsing, non-locale Date operations, URL,
URLSearchParams, URI, base64, clone, TextEncoder, TextDecoder, byte and text helpers,
performance measurements, events, abort signals, timers and byte streams are
available. The installed contract checks 403 of the 1,118 signatures and members in the two export
modules. [Missing signatures](../test/contract/missing.json) are
listed by import path, including the export modules.

The [pending list](../test/pending.json) records the exact diagnostics
for each client that cannot yet run. The [use list](../test/contract/uncovered.json)
records every declaration without a successful installed client.
The [test procedure](design.md#6-tests) rejects any stale entry.

Native tests cover output, closed pipes, math, number conversion, dates,
local time, the performance timeline and both directions of ICU domain
conversion. Installed Mojo clients exercise calendar boundaries, UTF-8 counts and
ordering, numeric operations, linked cancellation, zero and long
timers, reentrant cancellation, stream locks, tee cancellation, truncated
gzip, split input in all four supported encodings and release when the program ends. Portable
probes compare URL parsing, setters, search parameters, codecs, URI
and base64 with independent controls.

## Remaining groups

Implement the remaining
performance operations, crypto, fetch, WebSocket, Intl and locale
formatting. Until then the time zone label is the system abbreviation
as described in [Date](web/date.md).
