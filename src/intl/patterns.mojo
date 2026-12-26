# ICU date patterns, calendar defaults and time zones.
from .icu import International, NativeIntl, Formatter, prepare, checked, invalid, size_for, terminated, utf16, utf8
from ..text.cstring import copied


def _host_zone(lib: International) raises -> String:
    var read = lib.data.get_function[Int32]("ucal_getDefaultTimeZone" + lib.uc.suffix)
    var status = Int32(0)
    var length = read(Int(0), Int32(0), Pointer(to=status))
    var result = List[UInt16](length=size_for(status, length, "System zone"), fill=0)
    status = 0
    # ucal_getDefaultTimeZone needs the address of result for the call.
    length = read(result.unsafe_ptr(), Int32(len(result)), Pointer(to=status))
    checked(status, "System zone")
    return utf8(lib.uc, Span(result)[:Int(length)])


def system_zone(lib: International, zone: Optional[String]) raises -> String:
    var name = zone.value().copy() if zone else _host_zone(lib)
    var read = lib.data.get_function[Int32]("ucal_getCanonicalTimeZoneID" + lib.uc.suffix)
    var input = utf16(lib.uc, name)
    var status = Int32(0)
    var system = Int8(0)
    var first = UInt16(0)
    # The native calls borrow addresses from live storage (input, result).
    var length = read(input.unsafe_ptr(), Int32(len(input)), Pointer(to=first), Int32(1),
                      Pointer(to=system), Pointer(to=status))
    var result = List[UInt16](length=size_for(status, length, "Invalid time zone"), fill=0)
    status = 0
    length = read(input.unsafe_ptr(), Int32(len(input)), result.unsafe_ptr(), Int32(len(result)),
                  Pointer(to=system), Pointer(to=status))
    checked(status, "Invalid time zone")
    if not system:
        raise invalid("Invalid time zone")
    var canonical = utf8(lib.uc, Span(result)[:Int(length)])
    if canonical == "Etc/UTC" or canonical == "Etc/GMT":
        return "UTC"
    return canonical^


def style(value: String) -> Int32:
    if value == "full":
        return 0
    if value == "long":
        return 1
    if value == "medium":
        return 2
    if value == "short":
        return 3
    return -1


def _best_pattern(lib: International, skeleton: String, locale: String) raises -> List[UInt16]:
    var open = lib.data.get_function[Int]("udatpg_open" + lib.uc.suffix)
    var close = lib.data.get_function[NoneType]("udatpg_close" + lib.uc.suffix)
    var read = lib.data.get_function[Int32]("udatpg_getBestPatternWithOptions" + lib.uc.suffix)
    var input = utf16(lib.uc, skeleton)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (locale, input, output).
    var handle = open(locale.as_bytes().unsafe_ptr(), Pointer(to=status))
    checked(status, "Date patterns")
    if not handle:
        raise invalid("Date pattern allocation")
    try:
        var options = Int32(1 << 11)  # Match hour field length.
        var length = read(handle, input.unsafe_ptr(), Int32(len(input)), options, Int(0), Int32(0), Pointer(to=status))
        var output = List[UInt16](length=size_for(status, length, "Date pattern"), fill=0)
        status = 0
        length = read(handle, input.unsafe_ptr(), Int32(len(input)), options, output.unsafe_ptr(),
                      Int32(len(output)), Pointer(to=status))
        checked(status, "Date pattern")
        output.resize(Int(length), 0)
        return output^
    finally:
        close(handle)


def _pattern(format: Formatter) raises -> List[UInt16]:
    ref lib = format.service.get()
    var read = lib.data.get_function[Int32]("udat_toPattern" + lib.uc.suffix)
    var status = Int32(0)
    var length = read(format.address, Int8(0), Int(0), Int32(0), Pointer(to=status))
    var output = List[UInt16](length=size_for(status, length, "Formatter pattern"), fill=0)
    status = 0
    # udat_toPattern needs the address of output for the call.
    length = read(format.address, Int8(0), output.unsafe_ptr(), Int32(len(output)), Pointer(to=status))
    checked(status, "Formatter pattern")
    output.resize(Int(length), 0)
    return output^


def _skeleton(lib: International, pattern: List[UInt16]) raises -> List[UInt16]:
    var read = lib.data.get_function[Int32]("udatpg_getSkeleton" + lib.uc.suffix)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (pattern, output).
    var length = read(Int(0), pattern.unsafe_ptr(), Int32(len(pattern)), Int(0), Int32(0), Pointer(to=status))
    var output = List[UInt16](length=size_for(status, length, "Date skeleton"), fill=0)
    status = 0
    length = read(Int(0), pattern.unsafe_ptr(), Int32(len(pattern)), output.unsafe_ptr(),
                  Int32(len(output)), Pointer(to=status))
    checked(status, "Date skeleton")
    output.resize(Int(length), 0)
    return output^


def _cycle(pattern: List[UInt16]) -> Optional[String]:
    var quoted = False
    for c in pattern:
        if c == 39:
            quoted = not quoted
        elif not quoted:
            if c == 75:
                return String("h11")
            if c == 104:
                return String("h12")
            if c == 72:
                return String("h23")
            if c == 107:
                return String("h24")
    return None


def calendar(format: Formatter) raises -> String:
    ref lib = format.service.get()
    var get = lib.data.get_function[Int]("udat_getCalendar" + lib.uc.suffix)
    var type = lib.data.get_function[Int]("ucal_getType" + lib.uc.suffix)
    var status = Int32(0)
    var owner = get(format.address)
    if not owner:
        raise invalid("Missing calendar")
    var label = type(owner, Pointer(to=status))
    checked(status, "Calendar")
    if not label:
        raise invalid("Calendar type")
    var name = copied(label)
    if name == "gregorian":
        return "gregory"
    if name == "ethiopic-amete-alem":
        return "ethioaa"
    return name^


@fieldwise_init
struct Dates(Movable):
    var single: Formatter
    var pair: Formatter
    var zone: String
    var cycle: Optional[String]
    var locale: String


def _interval(service: NativeIntl, id: String, zone: List[UInt16], pattern: List[UInt16]) raises -> Formatter:
    ref lib = service.get()
    prepare(lib, "udtitvfmt_close")
    var open = lib.data.get_function[Int]("udtitvfmt_open" + lib.uc.suffix)
    var skeleton = _skeleton(lib, pattern)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (id, skeleton, zone).
    var address = open(id.as_bytes().unsafe_ptr(), skeleton.unsafe_ptr(), Int32(len(skeleton)),
                       zone.unsafe_ptr(), Int32(len(zone)), Pointer(to=status))
    checked(status, "Date interval")
    if not address:
        raise invalid("Date interval allocation")
    return Formatter(service, address, "udtitvfmt_close")


def dates(
    service: NativeIntl, locale: String, zone: Optional[String], styles: Tuple[Int32, Int32], skeleton: String
) raises -> Dates:
    ref lib = service.get()
    var id = terminated(locale)
    var name = system_zone(lib, zone)
    var tz = utf16(lib.uc, name)
    prepare(lib, "udat_close")
    var open = lib.data.get_function[Int]("udat_open" + lib.uc.suffix)
    var status = Int32(0)
    var address: Int
    if skeleton:
        var pattern = _best_pattern(lib, skeleton, id)
        # The native calls borrow addresses from live storage (id, tz, pattern).
        address = open(Int32(-2), Int32(-2), id.as_bytes().unsafe_ptr(), tz.unsafe_ptr(), Int32(len(tz)),
                       pattern.unsafe_ptr(), Int32(len(pattern)), Pointer(to=status))
    else:
        address = open(styles[1], styles[0], id.as_bytes().unsafe_ptr(), tz.unsafe_ptr(),
                       Int32(len(tz)), Int(0), Int32(0), Pointer(to=status))
    checked(status, "Date format")
    if not address:
        raise invalid("Date allocation")
    var format = Formatter(service, address, "udat_close")
    var used = _pattern(format)
    var pair = _interval(service, id, tz, used)
    return Dates(format^, pair^, name^, _cycle(used), locale.copy())
