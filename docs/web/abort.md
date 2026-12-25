# Cancellation

The [common interface](https://github.com/tsoniclang/globals-js/blob/main/docs/web/abort.md)
uses copyable controller and signal values. `src/abort.ts` owns
construction and observation. Its private handle in
`src/abort/handles.ts` owns a shared state for one signal. Every
`copy` retains that state. An ordinary read borrows it. A controller
exposes a signal field. All cancellation decisions belong to the
signal. The controller adds the public methods that can cause a
transition.

## A transition

`Shared<Mutex<State>>` gives the listener list one owner with short
mutating access. Several handles and the timer callback can share it.
Under the guard the first abort stores a reason, removes the listener
list and takes the subscriptions to parent signals. Release the guard
before invoking, closing subscriptions or releasing any owner. Every
later abort does nothing. The reason is absent before abort and can
be an empty string afterwards.

Registration assigns an id and returns an `EventSubscription`. Its
close operation uses a weak reference to the state. A late subscriber
gets a closed handle immediately. During delivery skip already closed
listeners. Mark each selected listener closed before its call. Report
errors through `subscriptions/report` without skipping later listeners.
A removal during delivery must be safe after detaching the list.
Holding only a subscription does not keep the source alive. The last
signal releases its remaining listeners without dispatch.

## Combinations and delay

`any` chooses the first input already aborted in argument order.
Otherwise give each input a listener with a weak reference to the
combined state. The result retains each input and its link, so a nested combination remains live. Disconnect
them when the result aborts or is released. An empty input yields a
signal with no source. A timeout uses the ordinary timer, including
the full unsigned delay. It dispatches `TimeoutError` asynchronously.
It must hold the signal through the timeout so an installed listener
can run after the caller gives up its own handle.

Dropping a controller does not abort a retained signal. A listener
waiting on that signal stays registered until closed, aborted or the
last owner releases it. The signal has no wait operation. An operation
using the signal must own it for the whole wait.

Check copies of a controller, loss of the original owner, abort with
and without a reason, cancellation during delivery, abort before
registration, parent selection, listener release, and asynchronous
timeout. Include an error followed by a second listener.

### Files of abort

- `src/abort.ts`
- `src/abort/handles.ts`
