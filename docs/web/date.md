# Date

`src/date/calendar.ts`, `src/date/iso.ts` and `src/date/local.ts` are
copied. `src/date.ts` has the public constructors, queries and conversions
of the reference class. Local construction takes exactly seven signed parts in a fixed array. Its `toLocale*` methods depend on `js:intl`.
`src/date.mojo` owns local time conversion and delegates real time and
UTC formatting to `src/text/clock.mojo`. The Node HTTP implementation
uses the same clock and English UTC date without a local time zone lookup. `src/date.rules.json`
records these effects.

| Function | Mojo |
| --- | --- |
| `nativeNow(): int64` | `clock_gettime(CLOCK_REALTIME)`; milliseconds since 1970, rounded down |
| `nativeLocalOffset(milliseconds: int64): int32` | Seconds east of UTC from `localtime_r` and `tm_gmtoff`. Preserve historical seconds. Only `getTimezoneOffset` converts to minutes west of UTC. |
| `nativeLocalInstant(localMilliseconds: int64): int64` | Resolve the normalized local wall clock to an instant using the offsets before and after a transition. |
| `nativeToUTCString`, `nativeToString`, `nativeToDateString`, `nativeToTimeString` | Format the UTC or local parts at the given instant. Use the Node ordering and English date fields, retaining the local offset where applicable. |

The shared [local calendar](https://github.com/tsoniclang/globals-js/blob/main/docs/web/date.md#local-construction-and-host-operations)
owns seven-part normalization, month carry, floor division, calendar days,
bounds and final range rejection. The native input is a normalized wall
time with one day of margin for the time zone. Read the local offsets two
days before and after that wall time. If the offsets agree, subtract that
offset. Otherwise subtract the earlier offset and check the offset at the
candidate instant. If it agrees, return that instant. Try the later offset
the same way. If neither agrees, use the earlier offset to advance by the
gap. A repeated time thus selects its earlier occurrence.

The shared `date/zone.ts` checks Paris in 1874, transitions in Paris and
Dublin in 2026, the skipped date in Apia in 2011, negative and large
fields and dates with large signed years. Compare `toUTCString`, `toDateString`,
the date, time and numeric offset of `toString` and `toTimeString`. The
name in parentheses belongs to the implementation. Use the glibc
abbreviation on every machine. This keeps writing a date independent
of ICU installation and avoids loading its data for a log entry.
For a full name use `DateTimeFormat` with `timeZoneName` set to `"long"`.
Compare the text before the opening parenthesis with JavaScript and
require a nonempty name in parentheses.

## Millisecond interval

`src/date/range.ts` chooses complete days whose milliseconds and
any zone offset fit a signed 64-bit count. Dividing 9223372036854775807
by 86400000 gives 106751991167 whole days. Leave one day at each
end for offsets. Reject a wall day outside the remaining interval
before multiplying. Check the final instant in the same interval.
Signed years use six to nine digits so each supported year round trips.
The installed native client checks the first and last millisecond,
one millisecond beyond each end, and dates outside the JavaScript range.

## Rules

The clock writes to a local timespec using a valid Linux clock id.
In-range dates fit the 64-bit time and the year field of `struct tm`.
The reentrant conversion writes to the caller's local buffer. These
queries cannot fail and work on any thread. The text queries use the
program thread and format the same bounded fields. The calendar and
formatting primitives accept the whole supported range, so they have
no additional failure. `nativeLocalInstant` reads the same bounded
offsets into local `struct tm` values. It keeps no loan, has no failure
channel and may run on any thread. No operation invokes program code.

### Files of date

- `src/date.mojo`
- `src/date.rules.json`
- `src/date.ts`
- `src/date/calendar.ts`
- `src/date/iso.ts`
- `src/date/local.ts`
- `src/date/range.ts`
