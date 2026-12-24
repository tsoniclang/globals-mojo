# performance

`performance.ts` has the class and its entries; `performance.mojo` has the clock and keeps the timeline. It is native to this library, because it needs a state.

`performance.ts` has static methods with one name, such as `mark`. The compiler refuses that today (BIND01), so the file was not compiled in this form; it was compiled with the methods renamed.

## State

`Timeline` is a state of the backend (part 5, section 9 of its design): one for each thread, made at the first call, released with the loop. It holds the recorded entries and the two origins of the thread's times.

The origin is the start of the process: the age of the process is `CLOCK_BOOTTIME` minus the start time in `/proc/self/stat`. `now()` is `CLOCK_MONOTONIC` minus the origin, in milliseconds with a fraction. `timeOrigin()` is the origin as a time since 1970. Without `/proc` the origin is the first call.

## Native functions

`nativeNow`, `nativeTimeOrigin`, `nativeRecord(name, entryType, startTime, duration)`, `nativeCount`, `nativeName(index)`, `nativeType(index)`, `nativeStart(index)`, `nativeDuration(index)`, `nativeClear(entryType, name)`. The index functions raise `ERR_OUT_OF_RANGE`.

## In the language

Marks, measures and the choice of entries. The entries are given in the order in which they were recorded. A negative start of a mark, a negative duration, three of `start`, `end` and `duration`, and a mark that is not set are errors with the prefix `ERR_INVALID_ARG_VALUE`.

`PerformanceObserver` is not written: it calls a function later, and the form of that is not fixed.
