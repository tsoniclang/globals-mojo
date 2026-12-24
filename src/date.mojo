# The clock and the local time of Date. The design is docs/lld/date.md.

from std.ffi import external_call


@fieldwise_init
struct Timespec(TrivialRegisterPassable):
    var seconds: Int64
    var nanoseconds: Int64


@fieldwise_init
struct CalendarTime(Copyable, Movable):
    """`struct tm` of glibc."""

    var seconds: Int32
    var minutes: Int32
    var hours: Int32
    var day: Int32
    var month: Int32
    var year: Int32
    var weekday: Int32
    var yearday: Int32
    var daylight: Int32
    var offset: Int64
    var zone: Int


def _empty() -> CalendarTime:
    return CalendarTime(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)


def nativeNow() -> Int64:
    var time = Timespec(0, 0)
    # CLOCK_REALTIME is 0. With this clock and a valid pointer the call cannot fail.
    _ = external_call["clock_gettime", Int32](Int32(0), Pointer(to=time))
    return time.seconds * 1000 + time.nanoseconds // 1_000_000


def nativeLocalOffset(milliseconds: Int64) -> Int32:
    """Minutes west of UTC at this moment, in the zone of the process."""
    var seconds = milliseconds // 1000
    var parts = _empty()
    # The moments of Date are far inside the range of localtime_r, so it does not fail.
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    # Toward zero, so an offset with seconds, as before 1900, loses them on both sides of UTC in the same way.
    var minutes = Int32(abs(parts.offset) // 60)
    return minutes if parts.offset < 0 else -minutes


# The limit of Date in milliseconds.
comptime _LIMIT: Int64 = 8_640_000_000_000_000


def _fits(value: Int64) -> Bool:
    return value >= Int64(Int32.MIN) and value <= Int64(Int32.MAX)


def nativeLocalToMilliseconds(
    year: Int32, month: Int32, day: Int32, hours: Int32, minutes: Int32, seconds: Int32, milliseconds: Int32
) -> Optional[Int64]:
    """The moment of these parts of local time, with `month` from 0. Parts outside of their range carry over, as in
    mktime. None outside of the range of Date."""
    var carried = Int64(seconds) + Int64(milliseconds) // 1000
    # The sum of two fields of 32 bits can leave that range, so whole minutes are carried on.
    var total_minutes = Int64(minutes) + carried // 60
    carried %= 60
    var shifted = Int64(year) - 1900
    if not _fits(total_minutes) or not _fits(shifted):
        return None
    var parts = _empty()
    parts.seconds = Int32(carried)
    parts.minutes = Int32(total_minutes)
    parts.hours = hours
    parts.day = day
    parts.month = month
    parts.year = Int32(shifted)
    parts.daylight = -1
    # mktime gives -1 both for a failure and for one second before 1970; only a success sets the weekday.
    parts.weekday = -1
    var result = external_call["mktime", Int64](Pointer(to=parts))
    if parts.weekday == -1 or result < -_LIMIT // 1000 or result > _LIMIT // 1000:
        return None
    var total = result * 1000 + Int64(milliseconds) % 1000
    if total < -_LIMIT or total > _LIMIT:
        return None
    return total
