# Events and subscriptions

The form takes `src/events.ts` and `src/subscriptions/handle.ts` from
globals-js. The installed interface, synchronous delivery and ownership
of transferred functions follow the [common event design](https://github.com/tsoniclang/globals-js/blob/main/docs/web/events.md).

An event source owns a list of entries under one mutex. Each entry
owns its callback, optional abort subscription and a subscription handle.
The handle shares one closed flag and a detach operation that holds a
weak reference to the source. Closing marks the flag first. Detach moves
the entry from the source before ending the abort subscription. Release
the source guard before any call, cleanup or release that can reenter.

Delivery snapshots the matching entries in registration order, retaining
only the callbacks and the state needed to skip closed entries. One-shot
delivery closes the handle before invocation, so a nested dispatch cannot
repeat that callback. Later additions wait for the next dispatch. A failed
callback leaves the rest of the snapshot eligible for delivery.

`src/subscriptions/report.ts` forwards the error text to one native
operation in `src/subscriptions/report.mojo`. The operation calls
`loop.call` with zero delay. Its handler raises the failure on the
owning loop after synchronous delivery. A pending failure at shutdown
also escapes through the handler's end. Deliver each failure at most
once. A successful dispatch never waits on this path.

## Local signal

The private module `src/events/wake.ts` declares NativeSignal,
nativeSignal, nativeWait and nativeWake. `src/events/__init__.mojo`
establishes the package. `src/events/wake.rules.json` and
`src/events/wake.mojo` bind these names to one Signal of the program
loop. The factory creates its token. Identity compares both slot and
generation. A copy shares the same token. The single waiter takes the
pending operation once. A wake schedules it on this loop, including a
wake before attachment. No program code can run during registration
or wake. None of these operations can fail under the single-waiter
contract. The token cannot cross threads. Node uses this implementation
with its own portable Wake class.

## Tests

Use all the shared event and subscription clients, including nested
dispatch, cancellation while delivering, a signal already aborted,
and closing a subscription twice. Check the later listener and the
uncaught failure independently in the failing client.

### Files of events

- `src/events.ts`
- `src/events/__init__.mojo`
- `src/events/wake.mojo`
- `src/events/wake.rules.json`
- `src/events/wake.ts`

### Files of subscriptions

- `src/subscriptions/__init__.mojo`
- `src/subscriptions/handle.ts`
- `src/subscriptions/report.mojo`
- `src/subscriptions/report.rules.json`
- `src/subscriptions/report.ts`
