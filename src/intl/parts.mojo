from std.memory import ArcPointer
from .icu import International, checked, invalid
from .icu import NativeIntl, Formatter, installed, Call
from ..system.loader import service as once


struct _Fields(Movable):
    var ucfpos_open: Call[Int]
    var ucfpos_close: Call[NoneType]
    var ufmtval_nextPosition: Call[Int8]
    var ucfpos_getCategory: Call[Int32]
    var ucfpos_getField: Call[Int32]
    var ucfpos_getIndexes: Call[NoneType]
    var ufmtval_getString: Call[Int]

    def __init__(out self) raises:
        ref lib = installed()
        self.ucfpos_open = lib.data.get_function[Int]("ucfpos_open" + lib.uc.suffix)
        self.ucfpos_close = lib.data.get_function[NoneType]("ucfpos_close" + lib.uc.suffix)
        self.ufmtval_nextPosition = lib.data.get_function[Int8]("ufmtval_nextPosition" + lib.uc.suffix)
        self.ucfpos_getCategory = lib.data.get_function[Int32]("ucfpos_getCategory" + lib.uc.suffix)
        self.ucfpos_getField = lib.data.get_function[Int32]("ucfpos_getField" + lib.uc.suffix)
        self.ucfpos_getIndexes = lib.data.get_function[NoneType]("ucfpos_getIndexes" + lib.uc.suffix)
        self.ufmtval_getString = lib.data.get_function[Int]("ufmtval_getString" + lib.uc.suffix)


def _load() raises -> _Fields:
    return _Fields()


@fieldwise_init
struct Field(Movable):
    var category: Int
    var id: Int
    var start: Int
    var end: Int


def fields(service: International, result: Int) raises -> List[Field]:
    ref calls = once["icu_fields"](_load)[]
    var create = calls.ucfpos_open
    var close = calls.ucfpos_close
    var next = calls.ufmtval_nextPosition
    var category = calls.ucfpos_getCategory
    var field = calls.ucfpos_getField
    var indexes = calls.ucfpos_getIndexes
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
    var read = once["icu_fields"](_load)[].ufmtval_getString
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


struct _Result(Movable):
    var create: Call[Int]
    var close: Call[NoneType]
    var convert: Call[Int]

    def __init__(out self, prefix: String) raises:
        ref lib = installed()
        self.create = lib.data.get_function[Int](prefix + "_openResult" + lib.uc.suffix)
        self.close = lib.data.get_function[NoneType](prefix + "_closeResult" + lib.uc.suffix)
        self.convert = lib.data.get_function[Int](prefix + "_resultAsValue" + lib.uc.suffix)


def _open[prefix: StaticString]() raises -> _Result:
    return _Result(String(prefix))


def _result[prefix: StaticString]() raises -> ref[ImmUntrackedOrigin] _Result:
    return once[prefix](_open[prefix])[]


def result_owner[prefix: StaticString](service: NativeIntl) raises -> Formatter:
    ref calls = _result[prefix]()
    var status = Int32(0)
    var address = calls.create(Pointer(to=status))
    checked(status, "Formatted result")
    if not address:
        raise invalid("Formatted result allocation")
    return Formatter(service, address, calls.close)


def result_value[prefix: StaticString](result: Formatter) raises -> Int:
    var status = Int32(0)
    var value = _result[prefix]().convert(result.address, Pointer(to=status))
    checked(status, "Formatted result")
    if not value:
        raise invalid("Missing formatted result")
    return value
