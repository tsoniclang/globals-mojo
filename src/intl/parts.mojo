from std.memory import ArcPointer
from .icu import International, checked, invalid
from .icu import NativeIntl, Formatter, prepare


@fieldwise_init
struct Field(Movable):
    var category: Int
    var id: Int
    var start: Int
    var end: Int


def fields(service: International, result: Int) raises -> List[Field]:
    ref lib = service.data
    ref suffix = service.uc.suffix
    var create = lib.get_function[Int]("ucfpos_open" + suffix)
    var close = lib.get_function[NoneType]("ucfpos_close" + suffix)
    var next = lib.get_function[Int8]("ufmtval_nextPosition" + suffix)
    var category = lib.get_function[Int32]("ucfpos_getCategory" + suffix)
    var field = lib.get_function[Int32]("ucfpos_getField" + suffix)
    var indexes = lib.get_function[NoneType]("ucfpos_getIndexes" + suffix)
    var status = Int32(0)
    var cursor = create(Pointer(to=status))
    checked(status, "Formatted field allocation")
    if not cursor:
        raise invalid("Formatted field allocation")
    try:
        var parts = List[Field]()
        while next(result, cursor, Pointer(to=status)):
            var group = category(cursor, Pointer(to=status))
            var key = field(cursor, Pointer(to=status))
            var start = Int32(0)
            var end = Int32(0)
            indexes(cursor, Pointer(to=start), Pointer(to=end), Pointer(to=status))
            checked(status, "Reading formatted fields")
            parts.append(Field(Int(group), Int(key), Int(start), Int(end)))
        checked(status, "Reading formatted fields")
        return parts^
    finally:
        close(cursor)


def formatted(service: International, result: Int) raises -> Span[UInt16, ImmUnsafeAnyOrigin]:
    # Borrowed from the UFormattedValue. Consume all slices before closing the result.
    var read = service.data.get_function[Int]("ufmtval_getString" + service.uc.suffix)
    var length = Int32(0)
    var status = Int32(0)
    var text = read(result, Pointer(to=length), Pointer(to=status))
    checked(status, "Reading formatted text")
    if not text or length < 0:
        raise invalid("Missing formatted text")
    # ICU lends the UTF-16 result until the formatter releases it.
    var start = Pointer[UInt16, ImmUnsafeAnyOrigin](unsafe_from_address=text)
    return Span[UInt16, ImmUnsafeAnyOrigin](unsafe_ptr=start, length=Int(length))


@fieldwise_init
struct Part(Movable):
    var kind: String
    var text: String
    var unit: Optional[String]
    var source: Optional[String]


@fieldwise_init
struct NativeParts(ImplicitlyCopyable, Identifiable):
    var entries: ArcPointer[List[Part]]

    def __is__(self, other: Self) -> Bool:
        return self.entries is other.entries

    def index(self, index: UInt32) raises -> Int:
        if Int(index) >= len(self.entries[]):
            raise invalid("Formatted part index")
        return Int(index)


def nativePartsCount(parts: NativeParts) -> UInt32:
    return UInt32(len(parts.entries[]))


def nativePartsText(parts: NativeParts) raises -> String:
    var result = String()
    for i in range(len(parts.entries[])):
        ref entry = parts.entries[][i]
        result += entry.text
    return result^


def nativeType(parts: NativeParts, index: UInt32) raises -> String:
    return parts.entries[][parts.index(index)].kind


def nativeValue(parts: NativeParts, index: UInt32) raises -> String:
    return parts.entries[][parts.index(index)].text


def nativeUnit(parts: NativeParts, index: UInt32) raises -> Optional[String]:
    return parts.entries[][parts.index(index)].unit


def nativeSource(parts: NativeParts, index: UInt32) raises -> Optional[String]:
    return parts.entries[][parts.index(index)].source


def result_owner(service: NativeIntl, prefix: String) raises -> Formatter:
    ref lib = service.get()
    var end = prefix + "_closeResult"
    prepare(lib, end)
    var create = lib.data.get_function[Int](prefix + "_openResult" + lib.uc.suffix)
    var status = Int32(0)
    var address = create(Pointer(to=status))
    checked(status, "Formatted result")
    if not address:
        raise invalid("Formatted result allocation")
    return Formatter(service, address, end^)


def result_value(result: Formatter, prefix: String) raises -> Int:
    ref lib = result.service.get()
    var convert = lib.data.get_function[Int](prefix + "_resultAsValue" + lib.uc.suffix)
    var status = Int32(0)
    var value = convert(result.address, Pointer(to=status))
    checked(status, "Formatted result")
    if not value:
        raise invalid("Missing formatted result")
    return value
