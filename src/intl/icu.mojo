# Versioned symbols of one ICU installation.
from std.memory import ArcPointer
from std.ffi import OwnedDLHandle, RTLD
from ..system.loader import service as once
from ..system.libraries import icuuc, icui18n


struct ICU(ImplicitlyCopyable, Identifiable):
    var library: ArcPointer[OwnedDLHandle]
    var suffix: String
    var major: Int
    var fallback: Bool

    def __init__(out self, var library: OwnedDLHandle, major: Int) raises:
        var suffix = String("_", major)
        try:
            _ = library.get_function[NoneType]("u_getVersion" + suffix)
        except:
            raise Error(String("ERR_ICU_MISSING: ", icuuc(major), " has no u_getVersion", suffix))
        self.library = ArcPointer(library^)
        self.suffix = suffix^
        self.major = major
        self.fallback = False

    def __is__(self, other: Self) -> Bool:
        return self.library is other.library


def load_icu(high: Int) raises -> Optional[ICU]:
    for major in range(high, 73, -1):
        var library: OwnedDLHandle
        try:
            library = OwnedDLHandle(icuuc(major), RTLD.NOW | RTLD.NODELETE)
        except:
            continue
        return ICU(library^, major)
    return None


struct International(Movable):
    var uc: ICU
    var data: OwnedDLHandle

    def __init__(out self, uc: ICU, var data: OwnedDLHandle) raises:
        try:
            _ = data.get_function[NoneType]("ucol_open" + uc.suffix)
        except:
            raise Error(String("ERR_ICU_MISSING: ", icui18n(uc.major), " has no ucol_open", uc.suffix))
        self.uc = uc.copy()
        self.data = data^


@fieldwise_init
struct NativeIntl(ImplicitlyCopyable, Identifiable):
    var data: Pointer[International, ImmUntrackedOrigin]

    def __is__(self, other: Self) -> Bool:
        return Int(self.data) == Int(other.data)

    def get(self) -> ref[ImmUntrackedOrigin] International:
        return self.data[]


struct Services(Defaultable, Movable):
    var selected: Optional[ICU]
    var loaded: Optional[NativeIntl]

    def __init__(out self):
        self.selected = None
        self.loaded = None


def _primary() raises -> ICU:
    var selected = load_icu(99)
    if not selected:
        raise Error(String("ERR_ICU_MISSING: ", icuuc(74), " or later is required"))
    return selected.take()


def common(mut services: Services) raises -> ICU:
    if not services.selected:
        services.selected = once["icu_common"](_primary)[].copy()
    return services.selected.value().copy()


def _pair() raises -> International:
    var uc = once["icu_common"](_primary)[].copy()
    while True:
        var data: OwnedDLHandle
        try:
            data = OwnedDLHandle(icui18n(uc.major), RTLD.NOW | RTLD.NODELETE)
        except:
            var lower = load_icu(uc.major - 1)
            if not lower:
                raise Error(String(
                    "ERR_ICU_MISSING: Intl requires matching ", icuuc(74), " and ", icui18n(74), " or later"
                ))
            uc = lower.take()
            uc.fallback = True
            continue
        return International(uc, data^)


def installed() raises -> ref[ImmUntrackedOrigin] International:
    return once["icu_intl"](_pair)[]


def intl(mut services: Services) raises -> NativeIntl:
    if not services.loaded:
        var loaded = NativeIntl(once["icu_intl"](_pair))
        services.selected = loaded.get().uc.copy()
        services.loaded = loaded
    return services.loaded.value()


comptime Call[R: TrivialRegisterPassable] = type_of(installed().data.get_function[R](""))


struct _Text(Movable):
    var decode: Call[Int]
    var encode: Call[Int]

    def __init__(out self, ref[ImmUntrackedOrigin] uc: ICU) raises:
        self.decode = uc.library[].get_function[Int]("u_strFromUTF8" + uc.suffix)
        self.encode = uc.library[].get_function[Int]("u_strToUTF8" + uc.suffix)


def primary() raises -> ref[ImmUntrackedOrigin] ICU:
    return once["icu_common"](_primary)[]


def _common_text() raises -> _Text:
    return _Text(primary())


def _intl_text() raises -> _Text:
    return _Text(installed().uc)


def versioned[key: StaticString, T: Movable](
    uc: ICU, high: def() thin raises -> T, low: def() thin raises -> T
) raises -> Pointer[T, ImmUntrackedOrigin]:
    # i18n may need a lower major than the standalone common library.
    if uc.fallback:
        return once[key + "_paired"](low)
    return once[key](high)


def _text(uc: ICU) raises -> ref[ImmUntrackedOrigin] _Text:
    return versioned["icu_text"](uc, _common_text, _intl_text)[]


def invalid(text: String) -> Error:
    return Error("ERR_INVALID_ARG_VALUE: " + text)


def checked(status: Int32, name: String) raises:
    if status > 0:
        raise invalid(String(name, " (ICU ", status, ")"))


def size_for(status: Int32, count: Int32, name: String) raises -> Int:
    if status != 15:  # Preflight normally produces U_BUFFER_OVERFLOW_ERROR.
        checked(status, name)
    if count < 0 or count == 2147483647:
        raise Error("ERR_OUT_OF_RANGE: ICU output length")
    return Int(count) + 1


def bytes_for(text: String) raises -> Int32:
    if text.byte_length() > 2147483647:
        raise Error("ERR_OUT_OF_RANGE: ICU input length")
    return Int32(text.byte_length())


def terminated(text: String) raises -> String:
    if "\0" in text:
        raise invalid("A locale identifier cannot contain a zero byte")
    return text + "\0"


def utf16(uc: ICU, text: String) raises -> List[UInt16]:
    var convert = _text(uc).decode
    var count = Int32(0)
    var status = Int32(0)
    var length = bytes_for(text)
    # The native calls borrow addresses from live storage (text, buffer).
    _ = convert(Int(0), Int32(0), Pointer(to=count), text.as_bytes().unsafe_ptr(), length, Pointer(to=status))
    var buffer = List[UInt16](length=size_for(status, count, "UTF-16"), fill=0)
    status = 0
    _ = convert(buffer.unsafe_ptr(), Int32(len(buffer)), Pointer(to=count),
                text.as_bytes().unsafe_ptr(), length, Pointer(to=status))
    checked(status, "UTF-16")
    buffer.resize(Int(count), 0)
    return buffer^


def utf8(uc: ICU, units: Span[UInt16, _]) raises -> String:
    var convert = _text(uc).encode
    var count = Int32(0)
    var status = Int32(0)
    # ICU writes through the address of a sized output buffer.
    _ = convert(Int(0), Int32(0), Pointer(to=count), units.unsafe_ptr(), Int32(len(units)), Pointer(to=status))
    var buffer = String()
    buffer.resize(size_for(status, count, "UTF-8"))
    status = 0
    _ = convert(buffer.unsafe_ptr_mut(), Int32(buffer.byte_length()), Pointer(to=count),
                units.unsafe_ptr(), Int32(len(units)), Pointer(to=status))
    checked(status, "UTF-8")
    buffer.resize(Int(count))
    return buffer^


@fieldwise_init
struct Formatter(Movable):
    var service: NativeIntl
    var address: Int
    var release: Call[NoneType]

    def __deinit__(deinit self):
        self.release(self.address)
