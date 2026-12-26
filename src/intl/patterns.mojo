# ICU date patterns, calendar defaults and time zones.
from .icu import International, NativeIntl, Formatter, checked, invalid, size_for, terminated, utf16, utf8
from ..text.cstring import copied
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ucal_getDefaultTimeZone: Call[Int32]
    var ucal_getCanonicalTimeZoneID: Call[Int32]
    var udatpg_open: Call[Int]
    var udatpg_close: Call[NoneType]
    var udatpg_getBestPatternWithOptions: Call[Int32]
    var udat_toPattern: Call[Int32]
    var udatpg_getSkeleton: Call[Int32]
    var udat_getCalendar: Call[Int]
    var ucal_getType: Call[Int]
    var udtitvfmt_close: Call[NoneType]
    var udtitvfmt_open: Call[Int]
    var udat_close: Call[NoneType]
    var udat_open: Call[Int]

    def __init__(out self) raises:
        ref lib = installed()
        self.ucal_getDefaultTimeZone = lib.data.get_function[Int32]("ucal_getDefaultTimeZone" + lib.uc.suffix)
        self.ucal_getCanonicalTimeZoneID = lib.data.get_function[Int32]("ucal_getCanonicalTimeZoneID" + lib.uc.suffix)
        self.udatpg_open = lib.data.get_function[Int]("udatpg_open" + lib.uc.suffix)
        self.udatpg_close = lib.data.get_function[NoneType]("udatpg_close" + lib.uc.suffix)
        self.udatpg_getBestPatternWithOptions = lib.data.get_function[Int32]("udatpg_getBestPatternWithOptions" + lib.uc.suffix)
        self.udat_toPattern = lib.data.get_function[Int32]("udat_toPattern" + lib.uc.suffix)
        self.udatpg_getSkeleton = lib.data.get_function[Int32]("udatpg_getSkeleton" + lib.uc.suffix)
        self.udat_getCalendar = lib.data.get_function[Int]("udat_getCalendar" + lib.uc.suffix)
        self.ucal_getType = lib.data.get_function[Int]("ucal_getType" + lib.uc.suffix)
        self.udtitvfmt_close = lib.data.get_function[NoneType]("udtitvfmt_close" + lib.uc.suffix)
        self.udtitvfmt_open = lib.data.get_function[Int]("udtitvfmt_open" + lib.uc.suffix)
        self.udat_close = lib.data.get_function[NoneType]("udat_close" + lib.uc.suffix)
        self.udat_open = lib.data.get_function[Int]("udat_open" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


def _host_zone(lib: International) raises -> String:
    ref calls = once["icu_patterns"](_load)[]
    var read = calls.ucal_getDefaultTimeZone
    var status = Int32(0)
    var length = read(Int(0), Int32(0), Pointer(to=status))
    var result = List[UInt16](length=size_for(status, length, "System zone"), fill=0)
    status = 0
    # ucal_getDefaultTimeZone needs the address of result for the call.
    length = read(result.unsafe_ptr(), Int32(len(result)), Pointer(to=status))
    checked(status, "System zone")
    return utf8(lib.uc, Span(result)[:Int(length)])


def system_zone(lib: International, zone: Optional[String]) raises -> String:
    ref calls = once["icu_patterns"](_load)[]
    var name = zone.value().copy() if zone else _host_zone(lib)
    var read = calls.ucal_getCanonicalTimeZoneID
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
    ref calls = once["icu_patterns"](_load)[]
    var open = calls.udatpg_open
    var close = calls.udatpg_close
    var read = calls.udatpg_getBestPatternWithOptions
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
    ref calls = once["icu_patterns"](_load)[]
    var read = calls.udat_toPattern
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
    ref calls = once["icu_patterns"](_load)[]
    var read = calls.udatpg_getSkeleton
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
    ref calls = once["icu_patterns"](_load)[]
    var get = calls.udat_getCalendar
    var type = calls.ucal_getType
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
    ref calls = once["icu_patterns"](_load)[]
    ref lib = service.get()
    var release = calls.udtitvfmt_close
    var open = calls.udtitvfmt_open
    var skeleton = _skeleton(lib, pattern)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (id, skeleton, zone).
    var address = open(id.as_bytes().unsafe_ptr(), skeleton.unsafe_ptr(), Int32(len(skeleton)),
                       zone.unsafe_ptr(), Int32(len(zone)), Pointer(to=status))
    checked(status, "Date interval")
    if not address:
        raise invalid("Date interval allocation")
    return Formatter(service, address, release)


def dates(
    service: NativeIntl, locale: String, zone: Optional[String], styles: Tuple[Int32, Int32], skeleton: String
) raises -> Dates:
    ref calls = once["icu_patterns"](_load)[]
    ref lib = service.get()
    var id = terminated(locale)
    var name = system_zone(lib, zone)
    var tz = utf16(lib.uc, name)
    var release = calls.udat_close
    var open = calls.udat_open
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
    var format = Formatter(service, address, release)
    var used = _pattern(format)
    var pair = _interval(service, id, tz, used)
    return Dates(format^, pair^, name^, _cycle(used), locale.copy())
