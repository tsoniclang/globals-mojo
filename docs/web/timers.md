# Timers

Use the [common declarations](https://github.com/tsoniclang/globals-js/blob/main/docs/web/timers.md).
The form takes `src/timers.ts`, `src/timers/handles.ts` and both rule
files. A timer handle identifies a registration on the current loop.
It is implicitly copyable. Equality of native identities uses the shared allocation, even after cancellation. Only the loop owns the callback.

## Scheduling

The operations of `src/timers/__init__.mojo` use
`src/timers/handles.mojo`, shared with node-mojo. The
`Tick(Callback)` trait takes the owning loop and no other input on
invocation. Convert unsigned milliseconds directly to unsigned
64-bit nanoseconds. Use zero for an immediate call or a microtask.
Scheduling order follows the runtime loop. A zero delay is asynchronous.
Applications cannot rely on a JavaScript queue order.

`schedule` returns the same state handle used by a loop handler. State
contains the runtime token while active, the original delay, the
reference flag and whether the user cancelled the registration. It
contains no callback. The state outlives a discarded user handle
until the call or its cancellation. A state loan never spans an
invocation, cancellation or callback release.

The same file supplies `Delivery[F: Tick]` for an idle
`loop.register` handler. Performance observers and Node transport
listeners request a turn with `loop.refresh`. Delivery invokes the
callback once on that turn and returns to idle. On cancellation or
shutdown it ends the callback on the owner loop. A pending delivery
uses no additional timer and owns no application data outside its
closure.

## Transitions

- A one-shot callback becomes inactive before invocation. A refresh
  during that invocation does nothing. An interval remains active.
- A successful interval call returns its delay to the runtime. Calling
  `refresh` passes the same timer token and delay to `loop.refresh`.
  During a call the refreshed deadline wins over the returned interval.
- Cancellation records the flag and ends an active registration with
  `loop.cancel`. Repeated cancellation and cancellation after a callback
  are harmless. Only the user can set the cancelled flag.
- The shared `is_closed()` operation tests for an absent token after
  completion or cancellation. Only a cancellation sets the cancelled
  flag. An inactive timer always reports no reference. Only active handles can
  change the flag. The flag does not keep the loop running after the last background task.
- A failed call propagates its failure to the loop. The handler ends the
  function once on completion, failure, cancellation and loop shutdown.
  The runtime defers the end of a currently executing handler until its
  call returns.

Check cancellation before invocation, cancellation from inside the
callback, refresh on an active and a completed timer, pending work at
shutdown, failures and one release per callback. Exercise zero and
4294967295 milliseconds, including a long timer that must remain
pending until a short timer cancels it. Check the reference flag through
two copies of the same handle.

### Files of timers

- `src/timers.rules.json`
- `src/timers.ts`
- `src/timers/__init__.mojo`
- `src/timers/handles.mojo`
- `src/timers/handles.rules.json`
- `src/timers/handles.ts`
