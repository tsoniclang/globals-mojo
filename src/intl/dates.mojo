from std.memory import ArcPointer
from .icu import NativeIntl, Formatter, International, checked, invalid, size_for, utf8
from .tags import nativeSystem as numbering
from .parts import Field, Part, NativeParts, formatted, fields, result_owner, result_value
from .patterns import Dates, dates, calendar, style
from .tags import to_id
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ufieldpositer_open: Call[Int]
    var ufieldpositer_next: Call[Int32]
    var ufieldpositer_close: Call[NoneType]
    var udat_formatForFields: Call[Int32]
    var udtitvfmt_formatToResult: Call[NoneType]

    def __init__(out self) raises:
        ref lib = installed()
        self.ufieldpositer_open = lib.data.get_function[Int]("ufieldpositer_open" + lib.uc.suffix)
        self.ufieldpositer_next = lib.data.get_function[Int32]("ufieldpositer_next" + lib.uc.suffix)
        self.ufieldpositer_close = lib.data.get_function[NoneType]("ufieldpositer_close" + lib.uc.suffix)
        self.udat_formatForFields = lib.data.get_function[Int32]("udat_formatForFields" + lib.uc.suffix)
        self.udtitvfmt_formatToResult = lib.data.get_function[NoneType]("udtitvfmt_formatToResult" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


@fieldwise_init
struct NativeDate(ImplicitlyCopyable, Identifiable):
    var data: ArcPointer[Dates]

    def __is__(self, other: Self) -> Bool:
        return self.data is other.data


def nativeStyle(
    service: NativeIntl, locale: String, var zone: Optional[String], date: String, time: String
) raises -> NativeDate:
    return NativeDate(ArcPointer(dates(service, locale, zone, (style(date), style(time)), "")))


def nativePattern(
    service: NativeIntl, locale: String, var zone: Optional[String], skeleton: String
) raises -> NativeDate:
    return NativeDate(ArcPointer(dates(service, locale, zone, (Int32(-1), Int32(-1)), skeleton)))


def nativeCalendar(handle: NativeDate) raises -> String:
    return calendar(handle.data[].single)


def nativeSystem(handle: NativeDate) raises -> String:
    return numbering(handle.data[].single.service, handle.data[].locale)


def nativeZone(handle: NativeDate) -> String:
    return handle.data[].zone


def nativeCycle(handle: NativeDate) -> Optional[String]:
    return handle.data[].cycle


def _time(value: Int64) raises -> Float64:
    if value < -8640000000000000 or value > 8640000000000000:
        raise invalid("Date is outside its supported range")
    return Float64(value)


def _name(id: Int) raises -> String:
    var names: List[String] = [
        "era", "year", "month", "day", "hour", "hour", "minute", "second", "fractionalSecond", "weekday",
        "day", "weekday", "week", "week", "dayPeriod", "hour", "hour", "timeZoneName", "year", "weekday",
        "year", "day", "millisecond", "timeZoneName", "timeZoneName", "weekday", "month", "quarter",
        "quarter", "timeZoneName", "yearName", "timeZoneName", "timeZoneName", "timeZoneName", "relatedYear",
        "dayPeriod", "dayPeriod", "literal",
    ]
    if id < 0:
        return "literal"
    if id >= len(names):
        raise invalid("Unknown date field")
    return names[id]


def _parts(
    service: International, text: Span[UInt16, _], positions: List[Field], pair: Bool
) raises -> NativeParts:
    var output = List[Part]()
    var at = 0
    while at < len(text):
        var stop = len(text)
        var side = -1
        var id = -1
        for i in range(len(positions)):
            ref pos = positions[i]
            if pos.category != 1 and pos.category != 4101:
                continue
            if pos.start > at:
                stop = min(stop, pos.start)
            elif pos.end > at:
                stop = min(stop, pos.end)
                if pos.category == 4101:
                    side = pos.id
                else:
                    id = pos.id
        var source: Optional[String] = None
        if pair:
            source = String("startRange" if side == 0 else "endRange" if side == 1 else "shared")
        var piece = utf8(service.uc, text[at:stop])
        if id < 0:
            piece = piece.replace(" ", " ")
        output.append(Part(_name(id), piece^, None, source^))
        at = stop
    return NativeParts(ArcPointer(output^))


def nativeFormat(handle: NativeDate, value: Int64) raises -> NativeParts:
    ref calls = once["icu_dates"](_load)[]
    var time = _time(value)
    ref single = handle.data[].single
    ref lib = single.service.get()
    var open = calls.ufieldpositer_open
    var next = calls.ufieldpositer_next
    var close = calls.ufieldpositer_close
    var format = calls.udat_formatForFields
    var status = Int32(0)
    var length = format(single.address, time, Int(0), Int32(0), Int(0), Pointer(to=status))
    var buffer = List[UInt16](length=size_for(status, length, "Date"), fill=0)
    status = 0
    var cursor = open(Pointer(to=status))
    checked(status, "Date fields")
    if not cursor:
        raise invalid("Date field allocation")
    try:
        # ICU needs the address of buffer for the call.
        length = format(single.address, time, buffer.unsafe_ptr(), Int32(len(buffer)), cursor, Pointer(to=status))
        checked(status, "Formatting date")
        var positions = List[Field]()
        var start = Int32(0)
        var end = Int32(0)
        while True:
            var id = next(cursor, Pointer(to=start), Pointer(to=end))
            if id < 0:
                break
            positions.append(Field(1, Int(id), Int(start), Int(end)))
        return _parts(lib, Span(buffer)[:Int(length)], positions, False)
    finally:
        close(cursor)


def nativeRange(handle: NativeDate, start: Int64, end: Int64) raises -> NativeParts:
    ref calls = once["icu_dates"](_load)[]
    ref pair = handle.data[].pair
    var format = calls.udtitvfmt_formatToResult
    var result = result_owner["udtitvfmt"](pair.service)
    var status = Int32(0)
    format(pair.address, _time(start), _time(end), result.address, Pointer(to=status))
    checked(status, "Formatting date range")
    return _interval_parts(result)


def _interval_parts(result: Formatter) raises -> NativeParts:
    ref lib = result.service.get()
    var value = result_value["udtitvfmt"](result)
    return _parts(lib, formatted(lib, value), fields(lib, value), True)
