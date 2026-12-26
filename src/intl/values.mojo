from std.collections import Set
from .tags import canonical_list, select
from ..text.cstring import copied
from .icu import NativeIntl, International, checked, invalid, terminated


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
    ref data = service.data
    ref suffix = service.uc.suffix
    var status = Int32(0)
    var result: Int
    if key == "calendar":
        var calendars = data.get_function[Int]("ucal_getKeywordValuesForLocale" + suffix)
        var calendar = String("calendar\0")
        var root = String("und\0")
        # The native calls borrow addresses from live storage (calendar, root, collation).
        result = calendars(calendar.as_bytes().unsafe_ptr(), root.as_bytes().unsafe_ptr(), Int8(0), Pointer(to=status))
    elif key == "collation":
        var collations = data.get_function[Int]("ucol_getKeywordValues" + suffix)
        var collation = String("collation\0")
        result = collations(collation.as_bytes().unsafe_ptr(), Pointer(to=status))
    elif key == "currency":
        var currencies = service.uc.library[].get_function[Int]("ucurr_openISOCurrencies" + suffix)
        result = currencies(Int32(0x7fffffff), Pointer(to=status))
    elif key == "numberingSystem":
        var systems = data.get_function[Int]("unumsys_openAvailableNames" + suffix)
        result = systems(Pointer(to=status))
    elif key == "timeZone":
        var zones = data.get_function[Int]("ucal_openTimeZoneIDEnumeration" + suffix)
        result = zones(Int32(2), Int(0), Int(0), Pointer(to=status))
    else:
        raise invalid("Unknown supported values key")
    checked(status, key)
    if result == 0:
        raise invalid("No ICU enumeration")
    return result


def _decimal(service: International, value: String) raises -> Bool:
    var create = service.data.get_function[Int]("unumsys_openByName" + service.uc.suffix)
    var close = service.data.get_function[NoneType]("unumsys_close" + service.uc.suffix)
    var test = service.data.get_function[Int8]("unumsys_isAlgorithmic" + service.uc.suffix)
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
    if key == "calendar" or key == "collation":
        if key == "collation" and (value == "search" or value == "standard"):
            return None
        var convert = service.uc.library[].get_function[Int]("uloc_toUnicodeLocaleType" + service.uc.suffix)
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
    if key == "unit":
        return _units()
    var close = service.uc.library[].get_function[NoneType]("uenum_close" + service.uc.suffix)
    var next = service.uc.library[].get_function[Int]("uenum_next" + service.uc.suffix)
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
