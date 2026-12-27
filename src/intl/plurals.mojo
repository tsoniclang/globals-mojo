from std.memory import ArcPointer
from .icu import NativeIntl, Formatter, checked, invalid, terminated, size_for, utf8
from .numbers import Numbers
from .tags import to_id, to_tag, locale_text
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var uplrules_close: Call[NoneType]
    var uplrules_openForType: Call[Int]
    var ures_openDirect: Call[Int]
    var ures_getByKey: Call[Int]
    var ures_close: Call[NoneType]
    var uplrules_selectFormatted: Call[Int32]
    var uplrules_selectForRange: Call[Int32]

    def __init__(out self) raises:
        ref lib = installed()
        self.uplrules_close = lib.data.get_function[NoneType]("uplrules_close" + lib.uc.suffix)
        self.uplrules_openForType = lib.data.get_function[Int]("uplrules_openForType" + lib.uc.suffix)
        self.ures_openDirect = lib.uc.library[].get_function[Int]("ures_openDirect" + lib.uc.suffix)
        self.ures_getByKey = lib.uc.library[].get_function[Int]("ures_getByKey" + lib.uc.suffix)
        self.ures_close = lib.uc.library[].get_function[NoneType]("ures_close" + lib.uc.suffix)
        self.uplrules_selectFormatted = lib.data.get_function[Int32]("uplrules_selectFormatted" + lib.uc.suffix)
        self.uplrules_selectForRange = lib.data.get_function[Int32]("uplrules_selectForRange" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


@fieldwise_init
struct _Rules(Movable):
    var handle: Formatter
    var numbers: Numbers


@fieldwise_init
struct NativePlural(ImplicitlyCopyable, Identifiable):
    var data: ArcPointer[_Rules]

    def __is__(self, other: Self) -> Bool:
        return self.data is other.data


def nativePlural(service: NativeIntl, locale: String, kind: String, spec: String) raises -> NativePlural:
    ref calls = once["icu_plurals"](_load)[]
    var tag = terminated(locale)
    var release = calls.uplrules_close
    var create = calls.uplrules_openForType
    var status = Int32(0)
    # uplrules_openForType needs the address of tag for the call.
    var rules = create(tag.as_bytes().unsafe_ptr(), Int32(1 if kind == "ordinal" else 0), Pointer(to=status))
    checked(status, "Invalid plural settings")
    if not rules:
        raise invalid("Plural rules allocation")
    var handle = Formatter(service, rules, release)
    return NativePlural(ArcPointer(_Rules(handle^, Numbers(service, locale, spec))))


def _select(owner: Formatter, result: Formatter, name: String) raises -> String:
    ref calls = once["icu_plurals"](_load)[]
    ref lib = owner.service.get()
    var read = calls.uplrules_selectForRange
    if name == "uplrules_selectFormatted":
        read = calls.uplrules_selectFormatted
    var status = Int32(0)
    var length = read(owner.address, result.address, Int(0), Int32(0), Pointer(to=status))
    var units = List[UInt16](length=size_for(status, length, "Plural category"), fill=0)
    status = 0
    # ICU needs the address of units for the call.
    length = read(owner.address, result.address, units.unsafe_ptr(), Int32(len(units)), Pointer(to=status))
    checked(status, "Plural category")
    return utf8(lib.uc, Span(units)[:Int(length)])


def nativeSelect(handle: NativePlural, value: Float64) raises -> String:
    return _select(handle.data[].handle, handle.data[].numbers.format(value), "uplrules_selectFormatted")


def nativeSelectRange(handle: NativePlural, start: Float64, end: Float64) raises -> String:
    return _select(handle.data[].handle, handle.data[].numbers.interval(start, end), "uplrules_selectForRange")


def nativePluralLocale(service: NativeIntl, locale: String) raises -> String:
    ref calls = once["icu_plurals"](_load)[]
    # ICU exposes the keys of the cardinal rule sets in its plurals resource bundle.
    ref uc = service.get().uc
    var bundle = calls.ures_openDirect
    var child = calls.ures_getByKey
    var close = calls.ures_close
    var status = Int32(0)
    var name = String("plurals\0")
    var key = String("locales\0")
    # The native calls borrow addresses from live storage (name, key, tag).
    var root = bundle(Int(0), name.as_bytes().unsafe_ptr(), Pointer(to=status))
    checked(status, "Plural rules resource")
    if not root:
        raise invalid("Missing plural rules resource")
    try:
        var locales = child(root, key.as_bytes().unsafe_ptr(), Int(0), Pointer(to=status))
        checked(status, "Plural locales")
        if not locales:
            raise invalid("Missing plural locales")
        try:
            var id = to_id(uc, locale)
            while id:
                var tag = terminated(id)
                status = 0
                var found = child(locales, tag.as_bytes().unsafe_ptr(), Int(0), Pointer(to=status))
                if found:
                    close(found)
                    return to_tag(uc, id)
                if status != 2:
                    checked(status, "Plural locale")
                id = locale_text(uc, "uloc_getParent", id)
            return locale.copy()
        finally:
            close(locales)
    finally:
        close(root)
