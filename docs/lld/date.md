# Date

`src/date/calendar.ts`, `src/date/iso.ts` and `src/date/local.ts` are
copied. `src/date.ts` has the public constructors, queries and conversions
of the reference class. Its `toLocale*` methods depend on `js:intl`.
`src/date.mojo` owns the clock and host conversions. `src/date.rules.json`
records these effects.

| Function | Mojo |
| --- | --- |
| `nativeNow(): int64` | `clock_gettime(CLOCK_REALTIME)`; milliseconds since 1970, rounded down |
| `nativeLocalOffset(milliseconds: int64): int32` | `localtime_r`, field `tm_gmtoff`; minutes west of UTC, toward zero |
| `nativeLocalToMilliseconds(parts: Slice<int32>): int64 \| null` | `mktime`; the parts are year, month from 0, day, hours, minutes, seconds, milliseconds; the year as written; parts outside of their range carry over; null outside of the range of `Date` |
| `nativeToUTCString`, `nativeToString`, `nativeToDateString`, `nativeToTimeString` | Format the UTC or local parts at the given instant. Use the Node ordering and English date fields, retaining the local offset where applicable. |

The zone is that of the process. Resolve a repeated local time to its
earlier occurrence. In a gap, advance by the size of the gap. Compare
local constructions and offsets around transitions with Node. Preserve
years 0 through 99 as written. The UTC calendar returns null for an
invalid date. Parsing a time requires an explicit zone.

## Rules

The clock writes to a local timespec using a valid Linux clock id.
In-range dates fit the 64-bit time and the year field of `struct tm`.
The reentrant conversion writes to the caller's local buffer. These
queries cannot fail and work on any thread. The text queries use the
program thread and format the same bounded fields. The calendar and
formatting primitives accept the whole supported range, so they have
no additional failure. `nativeLocalToMilliseconds` can run on any thread
with its own `struct tm`. It rejects a count other than seven and maps
an out-of-range instant to null. No call keeps a loan or calls the program.
