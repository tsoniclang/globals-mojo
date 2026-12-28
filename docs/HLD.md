# The installed globals library on Mojo

## Rules for the native source transition

Use one source in ets for runtime and library operations with the same
contract. Compile it to each target and use the target's own operations
where they meet the contract. Share a Rust host operation only after
individual approval when the target lacks it. Exclude TLS transport.
Keep plain HTTP and reject a secure transport before connecting, including
after a redirect. The error is `ERR_TLS_UNAVAILABLE: TLS is not part of the library`.

Descriptions of existing handwritten providers below record the migration
baseline. They grant no approval for additional native code. Retire these
providers as their checked replacements pass behavior and cost comparisons.
Only project code and target-owner dependencies are admissible. Review
indirect dependencies individually. No new C implementation or binding is
permitted. Every handwritten C#, Rust or Mojo file and function needs
explicit core approval, including tests.

Programs on Linux x64 and macOS on Apple silicon import `js:globals`, a public module such as `js:math`,
or the distinct `js:intl` entry. The [common contract](https://github.com/tsoniclang/globals-js/blob/main/docs/scope.md)
fixes names, signatures, ownership, failure points and observable results.
The [state](state.md) identifies work still needed to supply that contract.
The compiler has no cases for particular library names.

## Responsibilities

Use the native operation when it preserves the language result, source failure, ownership and cost. Keep any unchecked access at the individual operation. Name the invariant that makes it valid there. An external pointer does not extend the lifetime of its owner.

The language supplies values, loans and cleanup. The compiler runtime
owns the thread's loop, task and sequence frames, workers, descriptor
registrations, clocks used for scheduling and wake-ups. A native module
that needs the loop receives it from its caller. Loading a module starts
no work. After `main` returns, the loop waits for all background tasks.
A pending timer alone does not keep it running.
A timer's reference flag can be read and changed. It does not extend
the program lifetime on Mojo.

Tsonic owns portable algorithms and public interfaces. Mojo supplies
host operations and calls system libraries. The native modules select
the operating system at compile time. The [error numbers and clocks](design.md#error-numbers-and-clocks) and
[native library names](design.md#native-library-names) have one source for both packages.
Numeric operations use native types. Rounding follows the [shared library contract](https://github.com/tsoniclang/tsonic/blob/main/spec/current/lld/16-our-libraries.md).
See [Differences of the targets](differences.md) for numeric results,
time, text, locale and program lifetime. Typed JSON
belongs to the separate package `@tsonic/json`.

Both installed libraries take their shared native sources from this
repository. The node-mojo package pins the needed sources by commit and
checks each byte. Neither installed package loads the other at runtime.
The [module design](design.md) gives file ownership, native boundaries
and verification.

## Layers and dependencies

1. Values own conversions, data records and the corresponding host
   operations. Host output and ICU access support these operations.
2. Delivery owns subscriptions, events, abort, observation and timers.
   Timer registrations and the lifetime of a retained callback belong
   to the compiler loop.
3. Services provide output, web streams and the network APIs.
   [Network operations](network/design.md) use the same runtime loop.
   The [shared TLS context](network/tls.md#context-lifetime) binds server resumption to
   the client certificate policy, including a context selected by name.
   OpenSSL owns ticket protection and the handshake.
4. Exports assemble `js:globals` without adding operations.

## Tests

The pinned contract supplies the public signatures, installed programs,
controls and fixtures. Each client must build and run on its target
before its calls count. The full run checks signatures, uses and output
independently. It also compares the shared files directly with the pin.
