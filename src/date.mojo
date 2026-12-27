from std.ffi import external_call
from .text.clock import (
    CalendarTime, empty, append_time, append_padded, append_weekday,
    append_month, append_year, milliseconds_now, utc_text,
)


def nativeNow() -> Int64:
    return milliseconds_now()


def nativeToUTCString(milliseconds: Int64) -> String:
    return utc_text(milliseconds)


def _offset_at(seconds: Int64) -> Int64:
    var value = seconds
    var parts = empty()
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


def _append_date(mut out: List[UInt8], parts: CalendarTime):
    append_weekday(out, parts.weekday)
    out.append(UInt8(0x20))
    append_month(out, parts.month)
    out.append(UInt8(0x20))
    append_padded(out, Int64(parts.day), 2)
    out.append(UInt8(0x20))
    append_year(out, Int64(parts.year) + 1900)


def _append_zone(mut out: List[UInt8], parts: CalendarTime):
    var copy = parts.copy()
    var buffer = Array[UInt8, 64](fill=0)
    var format = String("%Z\0")
    # The native calls borrow addresses from live storage (buffer, format).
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
    append_padded(out, offset // 3600, 2)
    append_padded(out, (offset % 3600) // 60, 2)
    out.append(UInt8(0x20))
    out.append(UInt8(0x28))
    _append_zone(out, parts)
    out.append(UInt8(0x29))


def nativeToString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = empty()
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    _append_date(out, parts)
    out.append(UInt8(0x20))
    append_time(out, parts)
    _append_offset(out, parts)
    # The date fields and zone text form complete UTF-8.
    return String(unsafe_from_utf8=out)


def nativeToDateString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = empty()
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    _append_date(out, parts)
    # The date fields and separators are ASCII.
    return String(unsafe_from_utf8=out)


def nativeToTimeString(milliseconds: Int64) -> String:
    var seconds = milliseconds // 1000
    var parts = empty()
    _ = external_call["localtime_r", Int](Pointer(to=seconds), Pointer(to=parts))
    var out = List[UInt8](capacity=64)
    append_time(out, parts)
    _append_offset(out, parts)
    # The time fields and zone text form complete UTF-8.
    return String(unsafe_from_utf8=out)
