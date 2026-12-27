# performance

`performance.ts` exports the public classes from `performance/clock.ts`. The native clock and thread-local timeline live in `performance/clock.mojo`, shared with node-mojo.

`performance.ts` has static methods with one name, such as `mark`. The compiler selects each overload by its inputs.

## State

`Timeline` is a `Defaultable` state of the backend (part 5, section 5 of its design): one for each thread, made at the first call, released with the loop. It holds the recorded entries and the two origins of the thread's times.

The origin is the start of the process. On Linux take the age from
`CLOCK_BOOTTIME` minus the start ticks in `/proc/self/stat` divided by
the clock frequency. On macOS use `proc_pidinfo(PROC_PIDTBSDINFO)` and
subtract the process start in seconds and microseconds from real time.
If the process record is unavailable the timeline starts at first use.
`now()` measures fractional milliseconds from the origin with
`CLOCK_MONOTONIC`. `timeOrigin()` is the origin in milliseconds since 1970.
The system clock owns the host record and clock numbers.

The same source supplies the clock, entry storage and observer delivery
for `node:perf_hooks` on Mojo. An entry can hold a string detail. The
private `nativeRecord` operation accepts optional detail and `nativeDetail` reads it.
The `js:performance` calls record no detail and expose none.

## Native functions

`nativeNow`, `nativeTimeOrigin`, `nativeRecord(name, entryType, startTime, duration, detail)`, `nativeCount(source)`, `nativeName(source, index)`, `nativeType(source, index)`, `nativeStart(source, index)`, `nativeDuration(source, index)`, `nativeClear(entryType, name)`. The source of each indexed read is a private `NativeEntries`
handle. `nativeTimeline` supplies the live history, `nativeTake` the
detached buffer. The index functions raise `ERR_OUT_OF_RANGE`.

## In the language

Keep marks in recording order to resolve a name to its latest mark.
Return query snapshots in ascending start time, preserving recording order
for ties. Two endpoints give their signed difference, even in reverse
order. A duration with one endpoint determines the other. A computed
start may be negative. Otherwise start defaults to zero and end to now.
A duration alone has no effect, even if it is negative. A negative explicit
mark or measure endpoint, a negative duration with an endpoint, all three of `start`, `end` and `duration`, or a missing mark
raises `ERR_INVALID_ARG_VALUE`.
The public clear methods take zero arguments for all entries of a type
or a string for just that name. Only the native selector uses null.

## Native rules

Clock and timeline operations use the calling thread's timeline and may
run on any thread. Observer operations use the program thread. The three clock ids
exist on Linux and each call supplies its own timespec. The age lookup
has the defined first-use origin on a missing process record. Clock
queries, append, count and clear have no invalid input or system error
to propagate. Clear of an absent name has no effect. Indexed reads can fail
with an invalid index. `nativeObserve` raises `ERR_INVALID_ARG_VALUE`
when the observation mode changes without a disconnect. Entries own their label values. No call keeps a loan or
invokes program code.

## Observers

The calling thread's timeline owns its active subscriptions. Each
observer has one private handle with the selected entry types, a buffer
of pending entries in recording order and an idle registration on the
loop. The registration owns the zero-argument callback through the
shared [Delivery handler](timers.md#scheduling) in `src/timers/handles.mojo`. Only the program thread registers
observers. Recording a mark or measure copies the entry to each matching
buffer. The transition from an empty to a nonempty buffer requests one
turn through `refresh(timer, 0)`.

Tsonic checks the two forms of `observe`. Exactly one of `type` and
`entryTypes` must be present. Switching between forms requires a
disconnect. A list replaces the selection. A single type adds that
type and can request already recorded entries. The supported types are
`mark` and `measure`. Ignore unknown types. A clear operation affects
the timeline. It leaves already buffered entries alone.

The registered closure takes a snapshot and empties its buffer before
calling the user. It keeps no loan of the timeline or observer state.
Skip the user call when the buffer is empty. Deliver a stable sort by
start time, using the same ordering as timeline queries. A new record
from the callback can request the next turn. Report a failure through
the existing uncaught listener error path so the other observers of the
current turn still run. A direct `takeRecords` drains in recording
order, without sorting or invoking the callback.

A disconnect removes the subscription and clears both the selection and
the buffer. It preserves the callback for later use. The private holder's
drop disconnects and cancels the registration. The loop ends the callback
exactly once, after a running call returns or during loop teardown.
An idle registration never keeps a program alive past main.

### Files of performance

- `src/performance.ts`
- `src/performance/__init__.mojo`
- `src/performance/clock.mojo`
- `src/performance/clock.rules.json`
- `src/performance/clock.ts`
