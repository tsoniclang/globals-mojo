from std.memory import ArcPointer
from .icu import NativeIntl, International, checked, invalid, terminated, utf16, utf8
from .parts import NativeParts, Part, formatted, fields
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ulistfmt_openForType: Call[Int]
    var ulistfmt_formatStringsToResult: Call[NoneType]
    var ulistfmt_resultAsValue: Call[Int]
    var ulistfmt_close: Call[NoneType]
    var ulistfmt_openResult: Call[Int]
    var ulistfmt_closeResult: Call[NoneType]

    def __init__(out self) raises:
        ref lib = installed()
        self.ulistfmt_openForType = lib.data.get_function[Int]("ulistfmt_openForType" + lib.uc.suffix)
        self.ulistfmt_formatStringsToResult = lib.data.get_function[NoneType]("ulistfmt_formatStringsToResult" + lib.uc.suffix)
        self.ulistfmt_resultAsValue = lib.data.get_function[Int]("ulistfmt_resultAsValue" + lib.uc.suffix)
        self.ulistfmt_close = lib.data.get_function[NoneType]("ulistfmt_close" + lib.uc.suffix)
        self.ulistfmt_openResult = lib.data.get_function[Int]("ulistfmt_openResult" + lib.uc.suffix)
        self.ulistfmt_closeResult = lib.data.get_function[NoneType]("ulistfmt_closeResult" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


def _list(service: International, locale: String, kind: String, style: String) raises -> Int:
    ref calls = once["icu_lists"](_load)[]
    var open = calls.ulistfmt_openForType
    var tag = terminated(locale)
    var type = Int32(0 if kind == "conjunction" else 1 if kind == "disjunction" else 2)
    var width = Int32(0 if style == "long" else 1 if style == "short" else 2)
    var status = Int32(0)
    # ulistfmt_openForType needs the address of tag for the call.
    var formatter = open(tag.as_bytes().unsafe_ptr(), type, width, Pointer(to=status))
    checked(status, "Invalid list format")
    if not formatter:
        raise invalid("List formatter allocation")
    return formatter


def _items(service: International, formatter: Int, items: Span[String, _], result: Int) raises:
    if len(items) > 2147483647:
        raise invalid("Too many list elements")
    var strings = List[List[UInt16]](capacity=len(items))
    for item in items:
        strings.append(utf16(service.uc, item))
    _write(formatter, strings, result)


def _write(formatter: Int, strings: List[List[UInt16]], result: Int) raises:
    var write = once["icu_lists"](_load)[].ulistfmt_formatStringsToResult
    var data = List[Int](capacity=len(strings))
    var counts = List[Int32](capacity=len(strings))
    for text in strings:
        # The list retains each UTF-16 string while ICU reads the pointer array.
        data.append(Int(text.unsafe_ptr()))
        counts.append(Int32(len(text)))
    var status = Int32(0)
    write(formatter, data.unsafe_ptr(), counts.unsafe_ptr(), Int32(len(strings)), result, Pointer(to=status))
    checked(status, "Formatting list")


def _parts(service: International, result: Int) raises -> NativeParts:
    ref calls = once["icu_lists"](_load)[]
    var asValue = calls.ulistfmt_resultAsValue
    var status = Int32(0)
    var value = asValue(result, Pointer(to=status))
    checked(status, "Formatted list")
    if not value:
        raise invalid("Missing formatted list")
    var text = formatted(service, value)
    var parts = List[Part]()
    var positions = fields(service, value)
    for i in range(len(positions)):
        ref item = positions[i]
        if item.category == 3:
            var name = String("element" if item.id == 1 else "literal")
            parts.append(Part(name^, utf8(service.uc, text[item.start:item.end]), None, None))
    return NativeParts(ArcPointer(parts^))


def nativeList(
    service: NativeIntl, locale: String, kind: String, style: String, items: Span[String, _]
) raises -> NativeParts:
    ref calls = once["icu_lists"](_load)[]
    ref lib = service.get()
    var close = calls.ulistfmt_close
    var create = calls.ulistfmt_openResult
    var end = calls.ulistfmt_closeResult
    var formatter = _list(lib, locale, kind, style)
    try:
        var status = Int32(0)
        var result = create(Pointer(to=status))
        checked(status, "Creating list result")
        if not result:
            raise invalid("List result allocation")
        try:
            _items(lib, formatter, items, result)
            return _parts(lib, result)
        finally:
            end(result)
    finally:
        close(formatter)
