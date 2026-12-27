from std.memory import ArcPointer
from .icu import Formatter, NativeIntl, bytes_for, checked, invalid, terminated
from .locale import nativeKeyword
from .tags import nativeOverride
from .tags import to_id
from ..text.cstring import copied
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ucol_getAttribute: Call[Int32]
    var ucol_close: Call[NoneType]
    var ucol_open: Call[Int]
    var ucol_setAttribute: Call[NoneType]
    var ucol_getLocaleByType: Call[Int]
    var ucol_strcollUTF8: Call[Int32]

    def __init__(out self) raises:
        ref lib = installed()
        self.ucol_getAttribute = lib.data.get_function[Int32]("ucol_getAttribute" + lib.uc.suffix)
        self.ucol_close = lib.data.get_function[NoneType]("ucol_close" + lib.uc.suffix)
        self.ucol_open = lib.data.get_function[Int]("ucol_open" + lib.uc.suffix)
        self.ucol_setAttribute = lib.data.get_function[NoneType]("ucol_setAttribute" + lib.uc.suffix)
        self.ucol_getLocaleByType = lib.data.get_function[Int]("ucol_getLocaleByType" + lib.uc.suffix)
        self.ucol_strcollUTF8 = lib.data.get_function[Int32]("ucol_strcollUTF8" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


@fieldwise_init
struct NativeCollator(ImplicitlyCopyable, Identifiable):
    var item: ArcPointer[Formatter]

    def __is__(self, other: Self) -> Bool:
        return self.item is other.item

    def read(self, key: Int32) raises -> Int32:
        ref calls = once["icu_collator"](_load)[]
        var read = calls.ucol_getAttribute
        var status = Int32(0)
        var result = read(self.item[].address, key, Pointer(to=status))
        checked(status, "Reading a collation setting")
        return result


def nativeCollator(
    service: NativeIntl, locale: String, usage: String, var collation: Optional[String]
) raises -> NativeCollator:
    ref calls = once["icu_collator"](_load)[]
    ref lib = service.get()
    var id = to_id(lib.uc, locale)
    if collation:
        id = nativeOverride(service, id, "co", collation.value())
    if usage == "search":
        id = nativeOverride(service, id, "co", "search")
    var name = terminated(id)
    var release = calls.ucol_close
    var open = calls.ucol_open
    var status = Int32(0)
    # ucol_open needs the address of name for the call.
    var address = open(name.as_bytes().unsafe_ptr(), Pointer(to=status))
    checked(status, "Invalid collation")
    if not address:
        raise invalid("Collator allocation")
    return NativeCollator(ArcPointer(Formatter(service, address, release)))


def nativeAttributes(
    handle: NativeCollator, sensitivity: String, var numeric: Optional[Bool],
    var punctuation: Optional[Bool], var first: Optional[String]
) raises:
    ref calls = once["icu_collator"](_load)[]
    var set = calls.ucol_setAttribute
    var address = handle.item[].address
    var status = Int32(0)
    # ICU strength, case level, normalization, numeric collation, alternate handling and case first.
    var strength = 2 if sensitivity == "variant" else 1 if sensitivity == "accent" else 0
    set(address, Int32(5), Int32(strength), Pointer(to=status))
    set(address, Int32(3), Int32(17 if sensitivity == "case" else 16), Pointer(to=status))
    set(address, Int32(4), Int32(17), Pointer(to=status))
    if numeric:
        set(address, Int32(7), Int32(17 if numeric.value() else 16), Pointer(to=status))
    if punctuation:
        set(address, Int32(1), Int32(20 if punctuation.value() else 21), Pointer(to=status))
    if first:
        var order = 25 if first.value() == "upper" else 24 if first.value() == "lower" else 16
        set(address, Int32(2), Int32(order), Pointer(to=status))
    checked(status, "Invalid collation settings")


def nativeNumeric(handle: NativeCollator) raises -> Bool:
    return handle.read(7) == 17


def nativePunctuation(handle: NativeCollator) raises -> Bool:
    return handle.read(1) == 20


def nativeFirst(handle: NativeCollator) raises -> String:
    var order = handle.read(2)
    if order == 25:
        return "upper"
    if order == 24:
        return "lower"
    return "false"


def nativeCollation(handle: NativeCollator) raises -> String:
    ref calls = once["icu_collator"](_load)[]
    var locale = calls.ucol_getLocaleByType
    var status = Int32(0)
    var name = locale(handle.item[].address, Int32(1), Pointer(to=status))
    checked(status, "Collation locale")
    if name:
        var key = nativeKeyword(handle.item[].service, copied(name), "co")
        if key and key.value() != "search" and key.value() != "standard":
            return key.value()
    return "default"


def nativeCompare(handle: NativeCollator, a: String, b: String) raises -> Int32:
    ref calls = once["icu_collator"](_load)[]
    var compare = calls.ucol_strcollUTF8
    var status = Int32(0)
    # The native calls borrow addresses from live storage (a, b).
    var result = compare(handle.item[].address, a.as_bytes().unsafe_ptr(), bytes_for(a),
                         b.as_bytes().unsafe_ptr(), bytes_for(b), Pointer(to=status))
    checked(status, "Comparing strings")
    return result
