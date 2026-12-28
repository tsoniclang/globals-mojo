# Design

[Public interface](HLD.md) · [Implementation status](state.md)

## 1. Rules

Use the [common module designs](https://github.com/tsoniclang/globals-js/blob/main/docs/design.md)
for public types and behavior. This design records platform ownership
and native differences. Do not add a platform omission to accommodate
unfinished implementation. Each public module has the same import path
as its counterpart on JavaScript.

## 2. Module map

Each row names a module and the modules it may import. Installed
contract clients are in the pinned globals-js checkout. Tests specific
to this target and the source copier have their own rows.

| Layer | Module | Owns | May import | Folders | Public entries | Part | Tests |
| --- | --- | --- | --- | --- | --- | --- | --- |
| values | number | Whole numeric inputs and predicates | — | `src` | `src/number.ts` | `docs/web/number.md` | `contract/cases/number` |
| values | base64 | Latin-1 and Base64 conversion | text | `src` | `src/base64.ts` | `docs/web/base64.md` | `contract/cases/base64` |
| values | math | Constants and math operations | number | `src` | `src/math.ts` | `docs/web/math.md` | `contract/cases/math` |
| values | uri | Whole URI, components and escapes | text | `src`, `src/uri` | `src/uri.ts` | `docs/web/uri.md` | `contract/cases/uri` |
| values | clone | Copy by language ability | — | `src` | `src/clone.ts` | `docs/web/clone.md` | `contract/cases/clone` |
| values | text | Encoding and byte conversions | — | `src`, `src/text` | `src/text.ts` | `docs/web/text.md` | `contract/cases/text` |
| values | intl | Locale selection, calendars, presentation and segmentation | system, text | `src`, `src/intl` | `src/intl.ts` | `docs/web/intl.md` | `contract/cases/intl` |
| values | date | Calendar and time zone | intl, text | `src`, `src/date` | `src/date.ts` | `docs/web/date.md` | `contract/cases/date` |
| values | url | Address and search parameter state | intl, text | `src`, `src/url` | `src/url.ts` | `docs/web/url.md` | `contract/cases/url` |
| values | system | Native library names, OpenSSL loader, clocks, system errors and descriptor writes | text | `src/system` | — | `docs/design.md` | `test/native` |
| values | package | Native package initializer | — | `src` | — | `docs/design.md` | `test/support` |
| delivery | events | Event dispatch, subscriptions and private task signals | abort, performance, subscriptions | `src`, `src/events` | `src/events.ts` | `docs/web/events.md` | `contract/cases/events` |
| delivery | abort | Cancellation and linked signals | subscriptions, timers | `src`, `src/abort` | `src/abort.ts` | `docs/web/abort.md` | `contract/cases/abort` |
| delivery | timers | Scheduled callback handles | — | `src`, `src/timers` | `src/timers.ts` | `docs/web/timers.md` | `contract/cases/timers` |
| delivery | performance | Clock, timeline and observers | subscriptions, system, timers | `src`, `src/performance` | `src/performance.ts` | `docs/web/performance.md` | `contract/cases/performance` |
| delivery | subscriptions | Listener handles and error reporting | — | `src/subscriptions` | — | `docs/web/events.md` | `contract/cases/subscriptions` |
| services | streams | Byte streams and transforms | abort, events, subscriptions, system | `src`, `src/streams` | `src/streams.ts` | `docs/web/streams.md` | `contract/cases/streams` |
| services | fetch | HTTP requests, responses, body lifetime and form data | abort, crypto, events, network, streams, subscriptions, text, url | `src`, `src/fetch` | `src/fetch.ts` | `docs/web/fetch.md` | `contract/cases/fetch` |
| services | websocket | Connection, framing and listener lifetime | crypto, network, streams, subscriptions, text, timers, url | `src`, `src/websocket` | `src/websocket.ts` | `docs/web/websocket.md` | `contract/cases/websocket` |
| services | crypto | Key ownership, Web Crypto operations and random bytes | system, text | `src`, `src/crypto` | `src/crypto.ts` | `docs/web/crypto.md` | `contract/cases/crypto` |
| services | console | Output and groups | system | `src`, `src/console` | `src/console.ts` | `docs/web/console.md` | `contract/cases/console` |
| services | network | Sockets, TLS and HTTP transport | events, streams, subscriptions, system, text | `src/network` | — | `docs/network/design.md` | `test/network` |
| exports | globals | Re-exports of global operations | abort, base64, clone, console, crypto, date, events, fetch, math, number, performance, streams, text, timers, uri, url, websocket | `src` | `src/globals.ts` | `docs/design.md` | `contract/cases/globals` |
| tests | architecture | Verify the pinned reference and shared source bytes | form | `test/architecture` | — | `docs/design.md` | `test/architecture` |
| tests | platform | Installed clients, generated input and reference controls | form | `test/platform`, `test/platform/icu` | — | `docs/design.md` | `test/platform` |
| tests | support | Test runners | form, peers, platform | `test/support` | — | `docs/design.md` | `test/support` |
| tests | native | Native controls | console, date, fetch, intl, math, network, number, performance, streams, system, text, url, websocket | `test/native` | — | `docs/design.md` | `test/native` |
| tests | peers | Network peers and exchanges | form, network | `test/network` | — | `docs/design.md` | `test/network` |
| tests | form | Copy from the pinned source | — | `scripts` | — | `docs/design.md` | `test/architecture` |
| tests | cost | Paired measurements | — | `test/cost` | — | `docs/design.md` | `test/cost` |

### Structure check

The structure check in globals-js accepts a package root. Both JavaScript
libraries and their Mojo counterparts use the same check. Read the
eight-column map and the file lists in the indicated parts. Check all
local imports against the allowed modules and reject cycles and upwards
edges. A native companion belongs to the module of its declaration.
Read relative Mojo imports as links to a native file or the initializer
of a native package. Test programs may import modules by their path
from the package root.

Count at most 600 lines per file and 20 direct units per folder. Group
files sharing a stem, including native implementations, rules and
expected outputs. Mojo requires `__init__.mojo` in each package, so this
file does not count as a unit. Three units with the same first word
belong in a folder of that name. Keep runners in `test/support` and
other tests in their subject folders.

Check each implementation, including tests, for at most 60 physical
lines and five inputs. Read Tsonic and JavaScript functions with the
TypeScript parser in the compiler checkout. Count author inputs, excluding
`this`, `self` and the loop and state supplied by the compiler to a native
binding. The table lists each permitted larger signature by path,
qualified name and input count. An unused entry fails the check.

Use one calendar record for the fields of a moment. Validate key import
parameters by algorithm family and share the checks for key format and
curve. Preserve the order of those checks and their error text.

Keep a response's type, final URL and redirect flag together. Pass date
and time styles as one choice to the ICU formatter. Use the pinned
JavaScript checker in the source comparison before running any clients.

### Fixed inputs

| File | Function | Inputs | Reason |
| --- | --- | ---: | --- |
| `src/crypto.ts` | `SubtleCrypto.unwrapKey` | 7 | The Web Crypto operation takes wrapping, key and usage arguments in the public order. |
| `src/crypto/model.ts` | `CryptoKeyAlgorithm.constructor` | 6 | The shared key algorithm constructor takes the six public properties. |
| `src/date.ts` | `Date.constructor` | 6 | The Date overload takes the public calendar and clock components. |
| `src/date.ts` | `Date.constructor` | 7 | The Date overload takes the public calendar and clock components. |
| `src/date.ts` | `Date.UTC` | 7 | The Date overload takes the public calendar and clock components. |
| `src/intl/collator.ts` | `CollatorResolvedOptions.constructor` | 7 | The shared Intl constructor takes the resolved option fields in declaration order. |
| `src/intl/dates.ts` | `DateTimeResolvedOptions.constructor` | 8 | The shared Intl constructor takes the resolved option fields in declaration order. |
| `src/intl/numbers.ts` | `NumberResolvedOptions.constructor` | 11 | The shared Intl constructor takes the resolved option fields in declaration order. |
| `src/intl/plurals.ts` | `PluralRulesResolvedOptions.constructor` | 7 | The shared Intl constructor takes the resolved option fields in declaration order. |
| `src/network/selection.mojo` | `_choose` | 6 | The OpenSSL protocol selection callback fixes all six inputs. |

## 3. Shared sources

`form.json` records one commit of globals-js. The form consists of
portable Tsonic files, native declarations shared with JavaScript and
their common rules. Run `scripts/take-form.mjs` to take them from the
commit. Change their source only at the owner. `FORM_SOURCE` or the
sibling `globals-js` selects the checkout. Verify its revision before
using the live inventory or executing a client from it.

## 4. Shared platform operations

This package owns the URL algorithm, byte and text helpers, the UTC clock and date text in
`text/clock.mojo`, `system/write.mojo`, `text/cstring.mojo`, `system/errno.mojo` and `intl/icu.mojo`. It also owns the [network layer](network/design.md).
The private loop signal in `events/wake.mojo` serves stream and network
waiters in both packages. The node-mojo form consumes the private modules it uses. Shared source
fixes land here first. No process-global table bridges the packages.

### Error numbers and clocks

`system/errno.mojo` owns the ordered name and number rows of
`node:os.constants.errno`. Each row selects a number at compile time.
Keep aliases as separate rows. Borrow the immutable table in static
storage for runtime iteration. `errno_count()` gives the number of
rows and `errno_row(index)` gives a name and number for a valid index.
The native constants come from these rows. `code_name(code)` takes
the first matching name. For other codes use a host name where
available, then E followed by the number. `describe` appends the
system's message. Capture the number before another host call.

`system/clock.mojo` owns the process age in seconds and monotonic
nanoseconds. Both packages use these clocks for elapsed time. The
[performance timeline](web/performance.md) owns the conversion
to an origin and millisecond readings. The two host implementations
of process start and descriptor writes live in `system/linux.mojo`
and `system/macos.mojo`. Select the implementation at compile time.

### Native library names

`system/libraries.mojo` selects the ABI file names at compile time for
both packages. Linux uses `libNAME.so.MAJOR` and macOS uses
`libNAME.MAJOR.dylib`. Keep fixed names for zlib, both Brotli libraries,
Zstandard, nghttp2, c-ares and OpenSSL. For ICU, form the common and
internationalization names with the major under consideration. Use
these same names in loader errors. Loading, symbol lookup and handle
lifetimes remain with the individual services.

### OpenSSL loader

`OpenSSL` starts with two empty slots. Its `crypto()` and `tls()` methods
lend their respective handles under the [provider rules](network/tls.md).
The first request for either library opens libcrypto. Call
[`OPENSSL_init_crypto`](https://docs.openssl.org/3.0/man3/OPENSSL_init_crypto/)
with `OPENSSL_INIT_NO_ATEXIT` before exposing the handle or opening libssl.
A worker may be active when the program returns. No process exit handler
may release OpenSSL globals while the worker uses them. Leave those
globals to process exit. An embedding application that initializes OpenSSL
first must arrange this lifetime itself. A crypto request alone leaves
libssl unopened. Each owner keeps the borrowed handle alive for
the whole operation, including final release. Workers borrow the same immutable records. A TLS context or session can retain a resolved call using
`symbol[F](library, name)` in `src/system/openssl.mojo`. F is the C ABI function
type of the named symbol. The containing owner must retain the loader
until the last call, including closure. A missing symbol fails before
acquiring any resource whose cleanup would need it.
For repeated digest work the system loader can supply a `DigestCalls`
table. It owns one initialized crypto handle and the typed addresses
for digest context creation, copy, update, finalization and release,
including the HMAC operations. Resolve the complete group before
handing it out. The process keeps the table for every loop and worker.
Each active context also retains it until the last native call. Keep
the table immutable. Never share a mutable digest context or its
thread-local error state. TLS and other users pay no cost for this
group when they do not request it.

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

## 5. Native files

Pass a pointer to a live local directly to a synchronous native output parameter of the matching type. Pass the buffer extent in the unit required by the callee. Expose only the initialized prefix after checking the result. If a callback can outlive the call, keep its owner alive until the last callback. Never replace a checked length or a retained owner with an origin cast.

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

| Native source | Host interface |
| --- | --- |
| `text/base64.mojo` | Base64 for Latin-1 text, JWK and Node buffers |
| `crypto/` | OpenSSL 3 EVP operations, RAND_bytes and secret buffer disposal |
| `system/loader.mojo` | Publish one complete service record per package and process |
| `system/libraries.mojo` | File names for native library handles |
| `system/openssl.mojo` | Lazy OpenSSL 3 initialization before crypto or TLS, thread-local errors |
| `text/cstring.mojo` | Copies of terminated C strings and bounded byte buffers |
| `system/clock.mojo` | Monotonic time, real time and process age |
| `system/linux.mojo` | Linux procfs, pwritev2 and masked write fallback |
| `system/macos.mojo` | macOS proc_pidinfo, F_SETNOSIGPIPE and writev |
| `system/errno.mojo` | Error names, thread-local errno and strerror |
| `system/write.mojo` | Write completion, short transfers, polling and MSG_NOSIGNAL |
| `subscriptions/report.mojo` | A failed listener scheduled on the current loop |
| `timers/__init__.mojo` and `timers/handles.mojo` | Loop registration with the runtime timer token |
| `console/__init__.mojo` | Backtrace and monotonic clock |
| `websocket/lifetime.mojo` | Starts and retains a WebSocket activity on the loop |
| `websocket/frames.mojo` | Frames and masks a borrowed payload in one allocation |
| `performance/clock.mojo` | Timeline origin from the system clock |
| `date.mojo` and `text/clock.mojo` | Host calendar, 64-bit time and real-time clock |
| `intl/icu.mojo` | Versioned `libicuuc.so`, matching `libicui18n.so` for Intl and `RTLD_NODELETE` |

Use the array spread for a snapshot of contiguous values. Use
`text/join` to concatenate byte chunks. It checks the total against the
32-bit array bound before allocation, reserves once and copies each
nonempty part as a block. The output owns its storage. This is the
common operation for Fetch bodies, multipart forms and Node buffers.
It keeps no loan and calls no program code.

The root `pixi.toml` declares the required native packages and their
version ranges. The npm archive of `@tsonic/globals-mojo` includes this
file, `tsonic.json` and the sources. The Mojo command checks the project's
Pixi environment and links the installed sources under `node_modules`.
The release check installs both providers with npm and compiles one
program that uses both.

## 6. Tests

### Source and dependency checks

Use the shared source check in `libs/test/architecture/native.mjs`.
Run `npm run check:native` with the libraries repository next to this
one or set `TSONIC_LIBS` to that checkout. Freeze unapproved content by
digest and line count. Never admit a new entry in the replacement list.
The publication check rejects remaining files shipped by this package.

Run the native source check from the architecture test. Inventory tracked
and unignored new files across the repository, including tests. Compare
each C#, Rust and Mojo source against one of two disjoint lists under
`test/architecture/native/`. The approved list starts empty. A future
entry must name its exact file, purpose, reason ets cannot implement it
and the recorded approval of all three core reviewers. The replacement
list records the existing paths and line counts. It can only shrink.
Check it against the base revision so a new path or a raised limit cannot
pass by being added to the list. Require the recorded count to match the
file. Report missing, unexpected and changed files. Reject handwritten C.
Compiler output in ignored build directories is outside the inventory.

List the direct and indirect dependencies of each shipping configuration.
Check package identity, provenance and resolved version against the
approved graph, including native artifacts outside the package manager.
An unrecognized dependency or missing evidence fails verification.

### Paired measurements

Run the [paired measurements](https://github.com/tsoniclang/node-js/blob/main/docs/design.md#paired-measurements)
on one core. Require identical results and compare the best of 15 times
on each side under the [shared limits](https://github.com/tsoniclang/tsonic/blob/main/spec/current/lld/12-cases.md#cost-on-each-target). Keep
measurements separate from declaration coverage and ordinary tests.

Use the globals-js client with the native provider. Compare UTF-8
encoding and decoding to Mojo byte copies and validated string
construction. Compare the same en-US numbers to one ICU formatter
from ICU 78. Require the same strings and total sizes.

### Contract checks

`test/architecture/form.mjs` verifies the revision and the bytes of every shared file.
The native programs exercise the platform directly. On Linux the runner
uses a bounded systemd scope or a checked inherited scope. On macOS use
the Mojo driver’s `test/support/darwin.mjs` supervisor for each native
build and run, with 300 seconds and 6 GiB per command. Apply the
[Mac concurrency limits](https://github.com/tsoniclang/tsonic-mojo/blob/main/docs/design/lld/08-tests.md#7-limits-of-a-run) across all runners.
The portable probes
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

The installed programs in `test/platform` cover native results that a
portable client cannot assume. `test/support/installed.mjs` builds and runs
them with the same driver as the shared suite. Where present a
client's companion native file and call rules supply an independent
host observation or an ordinary sleep on the same loop. They check results and
errors independently of the shared declaration count.

### Files of system

- `src/system/__init__.mojo`
- `src/system/clock.mojo`
- `src/system/errno.mojo`
- `src/system/libraries.mojo`
- `src/system/loader.mojo`
- `src/system/linux.mojo`
- `src/system/macos.mojo`
- `src/system/openssl.mojo`
- `src/system/write.mojo`

### Files of package

- `src/__init__.mojo`

### Files of globals

- `src/globals.ts`

### Files of architecture

- `test/architecture/native/approved.tsv`
- `test/architecture/native/remaining.tsv`
- `test/architecture/form.mjs`

### Files of platform

- `test/platform/__init__.mojo`
- `test/platform/abort.ts`
- `test/platform/data.ts`
- `test/platform/decoder.ts`
- `test/platform/fetch.ts`
- `test/platform/groups.mjs`
- `test/platform/icu/duration.ts`
- `test/platform/icu/growth.ts`
- `test/platform/icu/parts.ts`
- `test/platform/interchange.mjs`
- `test/platform/intl.mjs`
- `test/platform/lookup.ts`
- `test/platform/numbers.mjs`
- `test/platform/observer-error.ts`
- `test/platform/observer.ts`
- `test/platform/release.out`
- `test/platform/release.ts`
- `test/platform/shutdown.out`
- `test/platform/shutdown.ts`
- `test/platform/streams.ts`
- `test/platform/timers.mojo`
- `test/platform/timers.rules.json`
- `test/platform/timers.ts`
- `test/platform/urls.mjs`
- `test/platform/values.ts`
- `test/platform/wrapping.ts`

### Files of support

- `test/support/installed.mjs`
- `test/support/language.mjs`
- `test/support/native.mjs`

### Native controls

Mac controls use one compilation thread per build and the two build slots
of the shared Darwin supervisor. Runtime controls use its execution slots.

Print the host, program and mode for each native control. On macOS repeat
the optimized socket program with the shared supervisor's `--leaks` mode,
including MallocScribble and MallocStackLogging. Require zero leaked
allocations at exit. The full address checks run on Linux only.

### Files of native

- `test/native/base64.mojo`
- `test/native/blob.mojo`
- `test/native/brotli.mojo`
- `test/native/compression.mojo`
- `test/native/console.mojo`
- `test/native/date.mojo`
- `test/native/domain.mojo`
- `test/native/errno.mojo`
- `test/native/frames.mojo`
- `test/native/intl.mojo`
- `test/native/join.mojo`
- `test/native/localtime.mojo`
- `test/native/math.mojo`
- `test/native/number.mojo`
- `test/native/openssl.mojo`
- `test/native/performance.mojo`
- `test/native/pipe.mojo`
- `test/native/pool.mojo`

### Files of peers

- `test/network/check.mjs`
- `test/network/exchange.mjs`
- `test/network/exchange.ts`
- `test/network/fetch.mjs`
- `test/network/fetch.ts`
- `test/network/framing.ts`
- `test/network/peer.mojo`
- `test/network/peer.rules.json`
- `test/network/peer.ts`
- `test/network/peers.mjs`
- `test/network/shutdown.ts`
- `test/network/socket.mojo`
- `test/network/tls.mojo`
- `test/network/websocket.mjs`
- `test/network/websocket.ts`

### Files of form

- `scripts/take-form.mjs`

### Files of cost

- `test/cost/web.mojo`


## Native service lifetime

The first use of a service opens its library and resolves its functions
together. Keep optional functions in optional fields and report a missing
one only on use. Streams, hashes and formatters retain the immutable
record. Their mutable state belongs to the instance. Choose the matching
ICU version and resolve its suffixed names during construction.

`system/loader.mojo` owns one atomic word per service. The package prefix
in `system/__init__.mojo` keeps the two providers independent. The
word starts at zero. Compare-exchange claims it for one constructor.
Publish the complete record with release ordering and read it with
acquire ordering. On failure restore zero and propagate the loader error.
Keep the bounded records and handles alive through process exit so
workers and destructors can still call them. System calls available
through the ordinary platform link use that link directly.

Open each library through `system/loader.mojo` with immediate, local
resolution and keep it loaded. On glibc add `RTLD_DEEPBIND` so internal
calls use the library's own definitions even when LLVM exports a different
Zlib or Zstd implementation. macOS uses two-level namespaces, and Linux
sanitizer tests omit deep binding to preserve allocator interception.

## Native resource lifetime

A shared library keeps its functions available. It does not retain objects
created by those functions. Borrow the resource owner in the helper that
calls native code. Read its address there. Keep child pointers within the
parent borrow and pass buffers as spans until the call.
