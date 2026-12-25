# Date

`src/date.ts`, `src/date/calendar.ts` and `src/date/iso.ts` are copied. They use only the language. `src/date.mojo` has the clock and the local time.

| Function | Mojo |
| --- | --- |
| `nativeNow(): int64` | `clock_gettime(CLOCK_REALTIME)`; milliseconds since 1970, rounded down |
| `nativeLocalOffset(milliseconds: int64): int32` | `localtime_r`, field `tm_gmtoff`; minutes west of UTC, toward zero |
| `nativeLocalToMilliseconds(parts: Slice<int32>): int64 \| null` | `mktime`; the parts are year, month from 0, day, hours, minutes, seconds, milliseconds; the year as written; parts outside of their range carry over; null outside of the range of `Date` |

The zone is that of the process, which the C library takes from `TZ`. A local time that does not exist, or that exists twice, is resolved as `mktime` of the C library resolves it with `tm_isdst = -1`.

`nativeLocalOffset` does not raise; `nativeLocalToMilliseconds` raises if it does not get seven parts. Both can be called on any thread.

The globals-js Date form declares these native operations for the local methods. The common UTC calendar keeps years 0 through 99 as written and refuses invalid dates. Parsing a time requires an explicit zone.
