from std.math import isfinite
from std.memory import ArcPointer
from .icu import NativeIntl, Formatter, checked, invalid, terminated
from .parts import NativeParts, result_owner
from .numbers import number_parts
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ureldatefmt_close: Call[NoneType]
    var ureldatefmt_open: Call[Int]
    var ureldatefmt_formatNumericToResult: Call[NoneType]
    var ureldatefmt_formatToResult: Call[NoneType]

    def __init__(out self) raises:
        ref lib = installed()
        self.ureldatefmt_close = lib.data.get_function[NoneType]("ureldatefmt_close" + lib.uc.suffix)
        self.ureldatefmt_open = lib.data.get_function[Int]("ureldatefmt_open" + lib.uc.suffix)
        self.ureldatefmt_formatNumericToResult = lib.data.get_function[NoneType]("ureldatefmt_formatNumericToResult" + lib.uc.suffix)
        self.ureldatefmt_formatToResult = lib.data.get_function[NoneType]("ureldatefmt_formatToResult" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


@fieldwise_init
struct NativeRelative(ImplicitlyCopyable, Identifiable):
    var data: ArcPointer[Formatter]

    def __is__(self, other: Self) -> Bool:
        return self.data is other.data


def nativeRelative(service: NativeIntl, locale: String, style: String) raises -> NativeRelative:
    ref calls = once["icu_relative"](_load)[]
    var id = terminated(locale)
    var width = Int32(0 if style == "long" else 1 if style == "short" else 2)
    var release = calls.ureldatefmt_close
    var open = calls.ureldatefmt_open
    var status = Int32(0)
    # ureldatefmt_open needs the address of id for the call.
    var address = open(id.as_bytes().unsafe_ptr(), Int(0), width, Int32(256), Pointer(to=status))
    checked(status, "Relative time")
    if not address:
        raise invalid("Relative time allocation")
    return NativeRelative(ArcPointer(Formatter(service, address, release)))


def _unit(unit: String) raises -> Int32:
    var labels: List[String] = ["year", "quarter", "month", "week", "day", "hour", "minute", "second"]
    for i in range(len(labels)):
        if unit == labels[i]:
            return Int32(i)
    raise invalid("Invalid relative time unit")


def nativeRender(handle: NativeRelative, numeric: String, value: Float64, unit: String) raises -> NativeParts:
    ref calls = once["icu_relative"](_load)[]
    if not isfinite(value):
        raise invalid("Non-finite relative time")
    var write = calls.ureldatefmt_formatToResult
    if numeric == "always":
        write = calls.ureldatefmt_formatNumericToResult
    var result = result_owner["ureldatefmt"](handle.data[].service)
    var status = Int32(0)
    write(handle.data[].address, value, _unit(unit), result.address, Pointer(to=status))
    checked(status, "Relative time")
    return number_parts["ureldatefmt"](result, value, value, unit.copy())
