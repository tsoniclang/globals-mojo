# Design

[Public interface](HLD.md) · [Implementation status](state.md)

## 1. Rules

Use the [common module designs](https://github.com/tsoniclang/globals-js/blob/main/docs/design.md)
for public types and behavior. This design records platform ownership
and native differences. Do not add a platform omission to accommodate
unfinished implementation. Each public module has the same import path
as its counterpart on JavaScript.

## 2. Module map

Each row owns one decision. Paths below are relative to `src`. Each
entry has its public type and value declarations in a `.ts` file.
The installed programs are in `contract/cases` in the reference checkout,
grouped under the same names.

| Layer | Module | Owns | May import | Part |
| --- | --- | --- | --- | --- |
| values | number | Whole numeric inputs and predicates | — | [number](web/number.md) |
| values | base64 | Latin-1 and Base64 conversion | text | [base64](web/base64.md) |
| values | math | Constants and math operations | number | [math](web/math.md) |
| values | uri | Whole URI, components and escapes | text | [URI](web/uri.md) |
| values | clone | Copy by language ability | — | [clone](web/clone.md) |
| values | text | Encoding and byte conversions | — | [text](web/text.md) |
| values | intl | Locale selection, calendars, presentation and segmentation | ICU | [Intl](web/intl.md) |
| values | date | Calendar and time zone | intl | [Date](web/date.md) |
| values | url | Address and search parameter state | text, ICU | [URL](web/url.md) |
| delivery | events | Event dispatch, subscriptions and private task signals | abort, performance, runtime loop | [events](web/events.md) |
| delivery | abort | Cancellation and linked signals | subscriptions, timers | [abort](web/abort.md) |
| delivery | timers | Scheduled callback handles | runtime loop | [timers](web/timers.md) |
| delivery | performance | Clock, timeline and observers | runtime loop, subscriptions, timers | [performance](web/performance.md) |
| services | streams | Byte streams and transforms | subscriptions, abort, events/wake, zlib, Brotli | [streams](web/streams.md) |
| services | fetch | HTTP requests, responses, body lifetime and form data | streams, text, abort, url, network, crypto | [fetch](web/fetch.md) |
| services | websocket | Connection, framing and listener lifetime | url, subscriptions, timers, network, crypto, text | [WebSocket](web/websocket.md) |
| services | crypto | Key ownership, Web Crypto operations and random bytes | OpenSSL, runtime loop | [crypto](web/crypto.md) |
| services | console | Output and groups | pipe | [console](web/console.md) |
| exports | globals | Re-exports only | public modules except Intl | [entry](HLD.md) |

Use a folder for each subject. The limit is 20 units per folder.
Companions with the same base name implement one unit. Files have at
most 600 lines. Implementation functions have at most 60 lines and five
inputs. Public signatures retain the arities specified in the contract.

## 3. Shared sources

`form.json` records one commit of globals-js. The form consists of
portable Tsonic files, native declarations shared with JavaScript and
their common rules. Run `scripts/take-form.mjs` to take them from the
commit. Change their source only at the owner. `FORM_SOURCE` or the
sibling `globals-js` selects the checkout. Verify its revision before
using the live inventory or executing a client from it.

## 4. Shared platform operations

This package owns the URL algorithm, byte and text helpers, Linux
`console/pipe.mojo`, `text/cstring.mojo`, `network/errors.mojo` and `intl/icu.mojo`. It also owns the [network layer](network/design.md).
The private loop signal in `events/wake.mojo` serves stream and network
waiters in both packages. The node-mojo form consumes the private modules it uses. Shared source
fixes land here first. No process-global table bridges the packages.

## 5. Native files

Use the [target's native file rules](https://github.com/tsoniclang/tsonic-mojo/blob/main/docs/design/lld/06-libraries.md#8-native-files).
Each native package has an initializer. Relative imports stay in the
installed source tree. The target gives a function an optional mutable
loop and optional state before its declared inputs. A state has a
default constructor, is local to one thread, and ends with the loop.
A native function takes no loan past the call.

Pass a local value's address to C as a pointer carrying the origin of
the loan. Conversion to an integer loses the origin. Use an integer
address only when the owner remains in use after the last call that
reads the address. This also applies to text stored inline and to
buffers kept by a builder until a later call.

The retained functions at the native scheduling boundary have type
`() => void`. Its trait refines the runtime's `Callback`. A loop handler
owns it, calls `invoke` on the owning loop and calls `end` once on
completion, cancellation or teardown. Release all state loans before
calling program code. Tsonic owns listener arguments and dispatch.

| Linux source | Host interface |
| --- | --- |
| `text/base64.mojo` | Base64 for Latin-1 text, JWK and Node buffers |
| `crypto/` | OpenSSL 3 EVP operations, RAND_bytes and secret buffer disposal |
| `network/openssl.mojo` | Lazy OpenSSL 3 initialization before crypto or TLS, thread-local errors |
| `text/cstring.mojo` | Copies of terminated C strings and bounded byte buffers |
| `network/errors.mojo` | Thread-local errno, `strerrorname_np` and `strerror` |
| `console/pipe.mojo` | `pwritev2`, `RWF_NOSIGNAL`, signal masks and `sigtimedwait` |
| `subscriptions/report.mojo` | A failed listener scheduled on the current loop |
| `timers/__init__.mojo` and `timers/handles.mojo` | Loop registration with the runtime timer token |
| `console/__init__.mojo` | Backtrace and monotonic clock |
| `websocket/lifetime.mojo` | Starts and retains a WebSocket activity on the loop |
| `websocket/frames.mojo` | Frames and masks a borrowed payload in one allocation |
| `performance.mojo` | Process start from `/proc/self/stat`, `CLOCK_BOOTTIME` and `sysconf` |
| `date.mojo` | glibc calendar, 64-bit time and real-time clock |
| `intl/icu.mojo` | Versioned `libicuuc.so`, matching `libicui18n.so` for Intl and `RTLD_NODELETE` |

Use the array spread for a snapshot of contiguous values. Use
`text/join` to concatenate byte chunks. It checks the total against the
32-bit array bound before allocation, reserves once and copies each
nonempty part as a block. The output owns its storage. This is the
common operation for Fetch bodies, multipart forms and Node buffers.
It keeps no loan and calls no program code.

## 6. Tests

`test/form.mjs` verifies the revision and the bytes of every shared file.
The native programs exercise the platform directly. The portable probes
compare larger tables with Node. The [shared runner](https://github.com/tsoniclang/globals-js/blob/main/docs/design.md#6-tests)
runs the installed clients through the Mojo driver and checks output,
error output and exit status. Use `TSONIC_DRIVER` for the client driver,
`TSONIC_MOJO` for Mojo and `TSONIC_JS` for portable probes.

The reference contract owns signatures, including public fields in their
declared order and every overload. Compare the declarations and the
exports in both directions. Only successfully built, executed and
verified clients contribute to the use count. Resolve these clients
against the reference sources so that a declaration's location stays
the same for both targets. A missing or changed signature, a failed
build or run, or a declaration without a passing client fails the
check.

The installed programs are in `contract/cases` in the reference checkout,
grouped under the same names.

| Layer | Module | Owns | May import | Part |
| --- | --- | --- | --- | --- |
| values | number | Whole numeric inputs and predicates | — | [number](web/number.md) |
| values | base64 | Latin-1 and Base64 conversion | text | [base64](web/base64.md) |
| values | math | Constants and math operations | number | [math](web/math.md) |
| values | uri | Whole URI, components and escapes | text | [URI](web/uri.md) |
| values | clone | Copy by language ability | — | [clone](web/clone.md) |
| values | text | Encoding and byte conversions | — | [text](web/text.md) |
| values | intl | Locale selection, calendars, presentation and segmentation | ICU | [Intl](web/intl.md) |
| values | date | Calendar and time zone | intl | [Date](web/date.md) |
| values | url | Address and search parameter state | text, ICU | [URL](web/url.md) |
| delivery | events | Event dispatch, subscriptions and private task signals | abort, performance, runtime loop | [events](web/events.md) |
| delivery | abort | Cancellation and linked signals | subscriptions, timers | [abort](web/abort.md) |
| delivery | timers | Scheduled callback handles | runtime loop | [timers](web/timers.md) |
| delivery | performance | Clock, timeline and observers | runtime loop, subscriptions, timers | [performance](web/performance.md) |
| services | streams | Byte streams and transforms | subscriptions, abort, events/wake, zlib, Brotli | [streams](web/streams.md) |
| services | fetch | HTTP requests, responses, body lifetime and form data | streams, text, abort, url, network, crypto | [fetch](web/fetch.md) |
| services | websocket | Connection, framing and listener lifetime | url, subscriptions, timers, network, crypto, text | [WebSocket](web/websocket.md) |
| services | crypto | Key ownership, Web Crypto operations and random bytes | OpenSSL, runtime loop | [crypto](web/crypto.md) |
| services | console | Output and groups | pipe | [console](web/console.md) |
| exports | globals | Re-exports only | public modules except Intl | [entry](HLD.md) |

Use a folder for each subject. The limit is 20 units per folder.
Companions with the same base name implement one unit. Files have at
most 600 lines. Implementation functions have at most 60 lines and five
inputs. Public signatures retain the arities specified in the contract.

## 3. Shared sources

`form.json` records one commit of globals-js. The form consists of
portable Tsonic files, native declarations shared with JavaScript and
their common rules. Run `scripts/take-form.mjs` to take them from the
commit. Change their source only at the owner. `FORM_SOURCE` or the
sibling `globals-js` selects the checkout. Verify its revision before
using the live inventory or executing a client from it.

## 4. Shared platform operations

This package owns the URL algorithm, byte and text helpers, Linux
`console/pipe.mojo`, `text/cstring.mojo`, `network/errors.mojo` and `intl/icu.mojo`. It also owns the [network layer](network/design.md).
The private loop signal in `events/wake.mojo` serves stream and network
waiters in both packages. The node-mojo form consumes the private modules it uses. Shared source
fixes land here first. No process-global table bridges the packages.

## 5. Native files

Use the [target's native file rules](https://github.com/tsoniclang/tsonic-mojo/blob/main/docs/design/lld/06-libraries.md#8-native-files).
Each native package has an initializer. Relative imports stay in the
installed source tree. The target gives a function an optional mutable
loop and optional state before its declared inputs. A state has a
default constructor, is local to one thread, and ends with the loop.
A native function takes no loan past the call.

Pass a local value's address to C as a pointer carrying the origin of
the loan. Conversion to an integer loses the origin. Use an integer
address only when the owner remains in use after the last call that
reads the address. This also applies to text stored inline and to
buffers kept by a builder until a later call.

The retained functions at the native scheduling boundary have type
`() => void`. Its trait refines the runtime's `Callback`. A loop handler
owns it, calls `invoke` on the owning loop and calls `end` once on
completion, cancellation or teardown. Release all state loans before
calling program code. Tsonic owns listener arguments and dispatch.

| Linux source | Host interface |
| --- | --- |
| `text/base64.mojo` | Base64 for Latin-1 text, JWK and Node buffers |
| `crypto/` | OpenSSL 3 EVP operations, RAND_bytes and secret buffer disposal |
| `network/openssl.mojo` | Lazy OpenSSL 3 initialization before crypto or TLS, thread-local errors |
| `text/cstring.mojo` | Copies of terminated C strings and bounded byte buffers |
| `network/errors.mojo` | Thread-local errno, `strerrorname_np` and `strerror` |
| `console/pipe.mojo` | `pwritev2`, `RWF_NOSIGNAL`, signal masks and `sigtimedwait` |
| `subscriptions/report.mojo` | A failed listener scheduled on the current loop |
| `timers/__init__.mojo` and `timers/handles.mojo` | Loop registration with the runtime timer token |
| `console/__init__.mojo` | Backtrace and monotonic clock |
| `websocket/lifetime.mojo` | Starts and retains a WebSocket activity on the loop |
| `websocket/frames.mojo` | Frames and masks a borrowed payload in one allocation |
| `performance.mojo` | Process start from `/proc/self/stat`, `CLOCK_BOOTTIME` and `sysconf` |
| `date.mojo` | glibc calendar, 64-bit time and real-time clock |
| `intl/icu.mojo` | Versioned `libicuuc.so`, matching `libicui18n.so` for Intl and `RTLD_NODELETE` |

Use the array spread for a snapshot of contiguous values. Use
`text/join` to concatenate byte chunks. It checks the total against the
32-bit array bound before allocation, reserves once and copies each
nonempty part as a block. The output owns its storage. This is the
common operation for Fetch bodies, multipart forms and Node buffers.
It keeps no loan and calls no program code.

## 6. Tests

`test/form.mjs` verifies the revision and the bytes of every shared file.
The native programs exercise the platform directly. The portable probes
compare larger tables with Node. The [shared runner](https://github.com/tsoniclang/globals-js/blob/main/docs/design.md#6-tests)
runs the installed clients through the Mojo driver and checks output,
error output and exit status. Use `TSONIC_DRIVER` for the client driver,
`TSONIC_MOJO` for Mojo and `TSONIC_JS` for portable probes.

The reference contract owns signatures, including public fields in their
declared order and every overload. The provider's
`test/contract/missing.json` lists missing signatures by public module.
`test/pending.json` lists each unfinished client with its exact diagnostics.
Only successfully built, executed and verified clients contribute to the
use count. Resolve these clients against the reference sources, so that
a declaration's location stays the same for both targets. The file
`test/contract/uncovered.json` holds every unused declaration by defining
file. Stale, extra or missing entries in any list fail the run. These
three inventories only shrink. Completion requires all three empty and
the temporary scope exception removed.

The installed programs in `test/mojo` cover native results that a
portable client cannot assume. `test/installed.mjs` builds and runs
them with the same driver as the shared suite. Where present a
client's companion native file and call rules supply an independent
host observation or an ordinary sleep on the same loop. They check results and
errors independently of the shared declaration count.
