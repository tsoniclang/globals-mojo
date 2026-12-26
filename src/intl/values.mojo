from std.collections import Set
from .tags import canonical_list, select
from ..text.cstring import copied
from .icu import NativeIntl, International, checked, invalid, terminated
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ucal_getKeywordValuesForLocale: Call[Int]
    var ucol_getKeywordValues: Call[Int]
    var ucurr_openISOCurrencies: Call[Int]
    var unumsys_openAvailableNames: Call[Int]
    var ucal_openTimeZoneIDEnumeration: Call[Int]
    var unumsys_openByName: Call[Int]
    var unumsys_close: Call[NoneType]
    var unumsys_isAlgorithmic: Call[Int8]
    var uloc_toUnicodeLocaleType: Call[Int]
    var uenum_close: Call[NoneType]
    var uenum_next: Call[Int]

    def __init__(out self) raises:
        ref lib = installed()
        self.ucal_getKeywordValuesForLocale = lib.data.get_function[Int]("ucal_getKeywordValuesForLocale" + lib.uc.suffix)
        self.ucol_getKeywordValues = lib.data.get_function[Int]("ucol_getKeywordValues" + lib.uc.suffix)
        self.ucurr_openISOCurrencies = lib.uc.library[].get_function[Int]("ucurr_openISOCurrencies" + lib.uc.suffix)
        self.unumsys_openAvailableNames = lib.data.get_function[Int]("unumsys_openAvailableNames" + lib.uc.suffix)
        self.ucal_openTimeZoneIDEnumeration = lib.data.get_function[Int]("ucal_openTimeZoneIDEnumeration" + lib.uc.suffix)
        self.unumsys_openByName = lib.data.get_function[Int]("unumsys_openByName" + lib.uc.suffix)
        self.unumsys_close = lib.data.get_function[NoneType]("unumsys_close" + lib.uc.suffix)
        self.unumsys_isAlgorithmic = lib.data.get_function[Int8]("unumsys_isAlgorithmic" + lib.uc.suffix)
        self.uloc_toUnicodeLocaleType = lib.uc.library[].get_function[Int]("uloc_toUnicodeLocaleType" + lib.uc.suffix)
        self.uenum_close = lib.uc.library[].get_function[NoneType]("uenum_close" + lib.uc.suffix)
        self.uenum_next = lib.uc.library[].get_function[Int]("uenum_next" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


# ECMA-402's sanctioned single units. The compound "-per-" forms are
# accepted in formatter options and never enumerate as additional units.
def _units() -> List[String]:
    return [
        "acre", "bit", "byte", "celsius", "centimeter", "day", "degree", "fahrenheit",
        "fluid-ounce", "foot", "gallon", "gigabit", "gigabyte", "gram", "hectare",
        "hour", "inch", "kilobit", "kilobyte", "kilogram", "kilometer", "liter",
        "megabit", "megabyte", "meter", "microsecond", "mile", "mile-scandinavian",
        "milliliter", "millimeter", "millisecond", "minute", "month", "nanosecond",
        "ounce", "percent", "petabyte", "pound", "second", "stone", "terabit",
        "terabyte", "week", "yard", "year",
    ]


def _enumeration(service: International, key: String) raises -> Int:
    ref calls = once["icu_values"](_load)[]
    var status = Int32(0)
    var result: Int
    if key == "calendar":
        var calendars = calls.ucal_getKeywordValuesForLocale
        var calendar = String("calendar\0")
        var root = String("und\0")
        # The native calls borrow addresses from live storage (calendar, root, collation).
        result = calendars(calendar.as_bytes().unsafe_ptr(), root.as_bytes().unsafe_ptr(), Int8(0), Pointer(to=status))
    elif key == "collation":
        var collations = calls.ucol_getKeywordValues
        var collation = String("collation\0")
        result = collations(collation.as_bytes().unsafe_ptr(), Pointer(to=status))
    elif key == "currency":
        var currencies = calls.ucurr_openISOCurrencies
        result = currencies(Int32(0x7fffffff), Pointer(to=status))
    elif key == "numberingSystem":
        var systems = calls.unumsys_openAvailableNames
        result = systems(Pointer(to=status))
    elif key == "timeZone":
        var zones = calls.ucal_openTimeZoneIDEnumeration
        result = zones(Int32(2), Int(0), Int(0), Pointer(to=status))
    else:
        raise invalid("Unknown supported values key")
    checked(status, key)
    if result == 0:
        raise invalid("No ICU enumeration")
    return result


def _decimal(service: International, value: String) raises -> Bool:
    ref calls = once["icu_values"](_load)[]
    var create = calls.unumsys_openByName
    var close = calls.unumsys_close
    var test = calls.unumsys_isAlgorithmic
    var name = terminated(value)
    var status = Int32(0)
    # ICU needs the address of name for the call.
    var id = create(name.as_bytes().unsafe_ptr(), Pointer(to=status))
    checked(status, "Numbering system")
    if id == 0:
        raise invalid("No ICU numbering system")
    var result = test(id) == 0
    close(id)
    return result


def _item(service: International, key: String, value: String) raises -> Optional[String]:
    ref calls = once["icu_values"](_load)[]
    if key == "calendar" or key == "collation":
        if key == "collation" and (value == "search" or value == "standard"):
            return None
        var convert = calls.uloc_toUnicodeLocaleType
        var label = terminated(key)
        var name = terminated(value)
        # The native calls borrow addresses from live storage (label, name).
        var address = convert(label.as_bytes().unsafe_ptr(), name.as_bytes().unsafe_ptr())
        if address == 0:
            return None
        # ICU may return the input if it is already a Unicode type.
        var output = copied(address)
        _ = name^
        return output^
    if key == "numberingSystem" and not _decimal(service, value):
        return None
    return value.copy()


def supported(service: International, key: String) raises -> List[String]:
    ref calls = once["icu_values"](_load)[]
    if key == "unit":
        return _units()
    var close = calls.uenum_close
    var next = calls.uenum_next
    var names = _enumeration(service, key)
    var result = List[String]()
    var seen = Set[String]()
    try:
        while True:
            var status = Int32(0)
            var address = next(names, Int(0), Pointer(to=status))
            checked(status, "ICU enumeration")
            if not address:
                break
            var value = _item(service, key, copied(address))
            if value and value.value() not in seen:
                seen.add(value.value())
                result.append(value.take())
    finally:
        close(names)
    return result^


def validate_unit(unit: String) raises:
    var words = unit.split("-per-")
    var units = _units()
    if len(words) == 0 or len(words) > 2:
        raise invalid("Invalid unit")
    for word in words:
        if String(word) not in units:
            raise invalid("Invalid unit")





def nativeSelected(services: NativeIntl, locales: Span[String, _]) raises -> String:
    return select(services.get().uc, locales)


def nativeGetCanonicalLocales(services: NativeIntl, locales: Span[String, _]) raises -> List[String]:
    return canonical_list(services.get().uc, locales)


def nativeSupportedValuesOf(services: NativeIntl, key: String) raises -> List[String]:
    return supported(services.get(), key)
