# performance

`performance.ts` has the class and its entries; `performance.mojo` has the clock and keeps the timeline. It is native to this library, because it needs a state.

`performance.ts` has static methods with one name, such as `mark`. The compiler selects each overload by its inputs.

## State

`Timeline` is a `Defaultable` state of the backend (part 5, section 9 of its design): one for each thread, made at the first call, released with the loop. It holds the recorded entries and the two origins of the thread's times.

The origin is the start of the process: the age of the process is `CLOCK_BOOTTIME` minus the start time in `/proc/self/stat`. `now()` is `CLOCK_MONOTONIC` minus the origin, in milliseconds with a fraction. `timeOrigin()` is the origin as a time since 1970. Without `/proc` the origin is the first call.

## Native functions

`nativeNow`, `nativeTimeOrigin`, `nativeRecord(name, entryType, startTime, duration)`, `nativeCount`, `nativeName(index)`, `nativeType(index)`, `nativeStart(index)`, `nativeDuration(index)`, `nativeClear(entryType, name)`. The index functions raise `ERR_OUT_OF_RANGE`.

## In the language

Keep marks in recording order to resolve a name to its latest mark.
Return query snapshots in ascending start time, preserving recording order
for ties. Two endpoints give their signed difference, even in reverse
order. A duration with one endpoint determines the other. A computed
start may be negative. Otherwise start defaults to zero and end to now.
A duration alone has no effect. A negative mark start, explicitly negative
duration, all three of `start`, `end` and `duration`, or a missing mark
raises `ERR_INVALID_ARG_VALUE`.
The public clear methods take zero arguments for all entries of a type
or a string for just that name. Only the native selector uses null.

## Native rules

All operations use the timeline of the calling thread. They need no
shared mutable storage and may run on any thread. The three clock ids
exist on Linux and each call supplies its own timespec. The age lookup
has the defined first-use origin on a missing process record. Clock
queries, append, count and clear have no invalid input or system error
to propagate. Clear of an absent name has no effect. Only indexed reads
can fail. Entries own their label values. No call keeps a loan or
invokes program code.
