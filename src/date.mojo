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


def _offset_at(seconds: Int64) -> Int64:
    var value = seconds
    var parts = _empty()
    _ = external_call["localtime_r", Int](Pointer(to=value), Pointer(to=parts))
    return parts.offset


def nativeLocalOffset(milliseconds: Int64) -> Int32:
    """Seconds east of UTC at this instant, including historical sub-minute offsets."""
    return Int32(_offset_at(milliseconds // 1000))


def nativeLocalInstant(localMilliseconds: Int64) -> Int64:
    """Use the earlier occurrence of a repeated time and advance over a gap."""
    var seconds = localMilliseconds // 1000
    var before = _offset_at(seconds - 172800)
    var after = _offset_at(seconds + 172800)
    if before != after and _offset_at(seconds - before) != before:
        if _offset_at(seconds - after) == after:
            return localMilliseconds - after * 1000
    return localMilliseconds - before * 1000


def _append_padded(mut out: List[UInt8], value: Int64, width: Int):
    var digits = Array[UInt8, 24](fill=0)
    var count = 0
    var rest = value
    if rest == 0:
        digits[0] = UInt8(0x30)
        count = 1
    else:
        while rest > 0:
            digits[count] = UInt8(48 + rest % 10)
            rest //= 10
            count += 1
    while count < width:
        digits[count] = UInt8(0x30)
        count += 1
    var at = count - 1
    while at >= 0:
        out.append(digits[at])
        at -= 1


def _append_year(mut out: List[UInt8], year: Int64):
    if year < 0:
        out.append(UInt8(0x2D))
        _append_padded(out, -year, 4)
    else:
        _append_padded(out, year, 4)


def _append_weekday(mut out: List[UInt8], day: Int32):
    if day == 0:
        out.extend("Sun".as_bytes())
    elif day == 1:
        out.extend("Mon".as_bytes())
    elif day == 2:
        out.extend("Tue".as_bytes())
    elif day == 3:
        out.extend("Wed".as_bytes())
    elif day == 4:
        out.extend("Thu".as_bytes())
    elif day == 5:
        out.extend("Fri".as_bytes())
    elif day == 6:
        out.extend("Sat".as_bytes())


def _append_month(mut out: List[UInt8], month: Int32):
    if month == 0:
        out.extend("Jan".as_bytes())
    elif month == 1:
        out.extend("Feb".as_bytes())
    elif month == 2:
        out.extend("Mar".as_bytes())
    elif month == 3:
        out.extend("Apr".as_bytes())
    elif month == 4:
        out.extend("May".as_bytes())
    elif month == 5:
        out.extend("Jun".as_bytes())
    elif month == 6:
        out.extend("Jul".as_bytes())
    elif month == 7:
        out.extend("Aug".as_bytes())
    elif month == 8:
        out.extend("Sep".as_bytes())
    elif month == 9:
        out.extend("Oct".as_bytes())
    elif month == 10:
        out.extend("Nov".as_bytes())
    elif month == 11:
        out.extend("Dec".as_bytes())


def _append_date(mut out: List[UInt8], parts: CalendarTime):
    _append_weekday(out, parts.weekday)
    out.append(UInt8(0x20))
    _append_month(out, parts.month)
    out.append(UInt8(0x20))
    _append_padded(out, Int64(parts.day), 2)
    out.append(UInt8(0x20))
    _append_year(out, Int64(parts.year) + 1900)


def _append_time(mut out: List[UInt8], parts: CalendarTime):
    _append_padded(out, Int64(parts.hours), 2)
    out.append(UInt8(0x3A))
    _append_padded(out, Int64(parts.minutes), 2)
    out.append(UInt8(0x3A))
    _append_padded(out, Int64(parts.seconds), 2)


def _append_zone(mut out: List[UInt8], parts: CalendarTime):
    var copy = parts.copy()
    var buffer = Array[UInt8, 64](fill=0)
    var format = String("%Z\0")
    var count = Int(external_call["strftime", Int](
        buffer.unsafe_ptr(), Int(64), format.unsafe_ptr(), Pointer(to=copy)
    ))
    if count > 63:
        count = 63
    for i in range(count):
        out.append(buffer[i])


def _append_offset(mut out: List[UInt8], parts: CalendarTime):
    out.append(UInt8(0x20))
    out.extend("GMT".as_bytes())
    var offset = parts.offset
    if offset < 0:
        out.append(UInt8(0x2D))
        offset = -offset
    else:
        out.append(UInt8(0x2B))
    _append_padded(out, offset // 3600, 2)
    _append_padded(out, (offset % 3600) // 60, 2)
    out.append(UInt8(0x20))
    out.append(UInt8(0x28))
    _append_zone(out, parts)
    out.append(UInt8(0x29))


def nativeToUTCString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = _empty()
    _ = external_call["gmtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    _append_weekday(out, parts.weekday)
    out.extend(", ".as_bytes())
    _append_padded(out, Int64(parts.day), 2)
    out.append(UInt8(0x20))
    _append_month(out, parts.month)
    out.append(UInt8(0x20))
    _append_year(out, Int64(parts.year) + 1900)
    out.append(UInt8(0x20))
    _append_time(out, parts)
    out.extend(" GMT".as_bytes())
    return String(unsafe_from_utf8=out)


def nativeToString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = _empty()
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    _append_date(out, parts)
    out.append(UInt8(0x20))
    _append_time(out, parts)
    _append_offset(out, parts)
    return String(unsafe_from_utf8=out)


def nativeToDateString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = _empty()
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    _append_date(out, parts)
    return String(unsafe_from_utf8=out)


def nativeToTimeString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = _empty()
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    _append_time(out, parts)
    _append_offset(out, parts)
    return String(unsafe_from_utf8=out)
