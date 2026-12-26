from std.math import isfinite
from std.memory import ArcPointer
from .icu import NativeIntl, Formatter, checked, invalid, prepare, terminated
from .parts import NativeParts, result_owner
from .numbers import number_parts


@fieldwise_init
struct NativeRelative(ImplicitlyCopyable, Identifiable):
    var data: ArcPointer[Formatter]

    def __is__(self, other: Self) -> Bool:
        return self.data is other.data


def nativeRelative(service: NativeIntl, locale: String, style: String) raises -> NativeRelative:
    ref lib = service.get()
    var id = terminated(locale)
    var width = Int32(0 if style == "long" else 1 if style == "short" else 2)
    prepare(lib, "ureldatefmt_close")
    var open = lib.data.get_function[Int]("ureldatefmt_open" + lib.uc.suffix)
    var status = Int32(0)
    # ureldatefmt_open needs the address of id for the call.
    var address = open(id.as_bytes().unsafe_ptr(), Int(0), width, Int32(256), Pointer(to=status))
    checked(status, "Relative time")
    if not address:
        raise invalid("Relative time allocation")
    return NativeRelative(ArcPointer(Formatter(service, address, "ureldatefmt_close")))


def _unit(unit: String) raises -> Int32:
    var labels: List[String] = ["year", "quarter", "month", "week", "day", "hour", "minute", "second"]
    for i in range(len(labels)):
        if unit == labels[i]:
            return Int32(i)
    raise invalid("Invalid relative time unit")


def nativeRender(handle: NativeRelative, numeric: String, value: Float64, unit: String) raises -> NativeParts:
    if not isfinite(value):
        raise invalid("Non-finite relative time")
    ref service = handle.data[].service.get()
    var op = String("ureldatefmt_formatNumericToResult" if numeric == "always" else "ureldatefmt_formatToResult")
    var write = service.data.get_function[NoneType](op + service.uc.suffix)
    var result = result_owner(handle.data[].service, "ureldatefmt")
    var status = Int32(0)
    write(handle.data[].address, value, _unit(unit), result.address, Pointer(to=status))
    checked(status, "Relative time")
    return number_parts(result, "ureldatefmt", value, value, unit.copy())
