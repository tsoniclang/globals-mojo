from std.math import isfinite, isnan
from std.memory import ArcPointer, bitcast
from .icu import NativeIntl, International, Formatter, checked, invalid, terminated, utf16, utf8, bytes_for
from .icu import installed, Call
from ..system.loader import service as once
from .parts import Field, NativeParts, Part, fields, formatted, result_owner, result_value
from ..text.cstring import copied


struct _Calls(Movable):
    var unumf_close: Call[NoneType]
    var unumrf_close: Call[NoneType]
    var ucurr_getDefaultFractionDigits: Call[Int32]
    var unumrf_openForSkeletonWithCollapseAndIdentityFallback: Call[Int]
    var unumf_openForSkeletonAndLocale: Call[Int]
    var unumf_formatDouble: Call[NoneType]
    var unumrf_formatDoubleRange: Call[NoneType]
    var unumf_resultToString: Call[Int32]
    var unumf_formatDecimal: Call[NoneType]

    def __init__(out self) raises:
        ref lib = installed()
        self.unumf_close = lib.data.get_function[NoneType]("unumf_close" + lib.uc.suffix)
        self.unumrf_close = lib.data.get_function[NoneType]("unumrf_close" + lib.uc.suffix)
        self.ucurr_getDefaultFractionDigits = lib.uc.library[].get_function[Int32]("ucurr_getDefaultFractionDigits" + lib.uc.suffix)
        self.unumrf_openForSkeletonWithCollapseAndIdentityFallback = lib.data.get_function[Int]("unumrf_openForSkeletonWithCollapseAndIdentityFallback" + lib.uc.suffix)
        self.unumf_openForSkeletonAndLocale = lib.data.get_function[Int]("unumf_openForSkeletonAndLocale" + lib.uc.suffix)
        self.unumf_formatDouble = lib.data.get_function[NoneType]("unumf_formatDouble" + lib.uc.suffix)
        self.unumrf_formatDoubleRange = lib.data.get_function[NoneType]("unumrf_formatDoubleRange" + lib.uc.suffix)
        self.unumf_resultToString = lib.data.get_function[Int32]("unumf_resultToString" + lib.uc.suffix)
        self.unumf_formatDecimal = lib.data.get_function[NoneType]("unumf_formatDecimal" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


def _calls() raises -> Pointer[_Calls, ImmUntrackedOrigin]:
    return once["icu_numbers"](_load)


def nativeCurrencyDigits(service: NativeIntl, code: String) raises -> Int32:
    ref uc = service.get().uc
    var digits = _calls()[].ucurr_getDefaultFractionDigits
    var name = utf16(uc, code)
    name.append(0)
    var status = Int32(0)
    # ucurr_getDefaultFractionDigits needs the address of name for the call.
    var count = digits(name.unsafe_ptr(), Pointer(to=status))
    checked(status, "Currency precision")
    return count


def _formatter(calls: _Calls, service: NativeIntl, locale: String, spec: String, pair: Bool) raises -> Formatter:
    ref lib = service.get()
    var id = terminated(locale)
    var skeleton = utf16(lib.uc, spec)
    var status = Int32(0)
    var close = calls.unumrf_close if pair else calls.unumf_close
    var address: Int
    if pair:
        var range = calls.unumrf_openForSkeletonWithCollapseAndIdentityFallback
        # Automatic affix collapse. Identical endpoints format as an approximation.
        # The native calls borrow addresses from live storage (skeleton, id).
        address = range(skeleton.unsafe_ptr(), Int32(len(skeleton)), Int32(0), Int32(2),
                        id.as_bytes().unsafe_ptr(), Int(0), Pointer(to=status))
    else:
        var number = calls.unumf_openForSkeletonAndLocale
        address = number(skeleton.unsafe_ptr(), Int32(len(skeleton)), id.as_bytes().unsafe_ptr(), Pointer(to=status))
    if status > 0 or not address:
        raise invalid("Invalid number format " + spec)
    return Formatter(service, address, close)


struct Numbers(Movable):
    var calls: Pointer[_Calls, ImmUntrackedOrigin]
    var single: Formatter
    var pair: Formatter
    var number_result: Formatter
    var range_result: Formatter

    def __init__(out self, service: NativeIntl, locale: String, spec: String) raises:
        self.calls = _calls()
        self.single = _formatter(self.calls[], service, locale, spec, False)
        self.pair = _formatter(self.calls[], service, locale, spec, True)
        self.number_result = result_owner["unumf"](service)
        self.range_result = result_owner["unumrf"](service)

    def format(self, value: Float64) raises -> ref[self] Formatter:
        var write = self.calls[].unumf_formatDouble
        var status = Int32(0)
        write(self.single.address, value, self.number_result.address, Pointer(to=status))
        checked(status, "Formatting number")
        return self.number_result

    def interval(self, start: Float64, end: Float64) raises -> ref[self] Formatter:
        if isnan(start) or isnan(end):
            raise invalid("NaN range endpoint")
        var write = self.calls[].unumrf_formatDoubleRange
        var status = Int32(0)
        write(self.pair.address, start, end, self.range_result.address, Pointer(to=status))
        checked(status, "Formatting range")
        return self.range_result


@fieldwise_init
struct NativeNumber(ImplicitlyCopyable, Identifiable):
    var data: ArcPointer[Numbers]

    def __is__(self, other: Self) -> Bool:
        return self.data is other.data


def nativeNumber(service: NativeIntl, locale: String, spec: String) raises -> NativeNumber:
    return NativeNumber(ArcPointer(Numbers(service, locale, spec)))


def _kind(id: Int, unit: Bool, value: Float64) raises -> String:
    if id < 0:
        return "literal"
    if id == 0 and not isfinite(value):
        if isnan(value):
            return "nan"
        return "infinity"
    if id == 10:
        if bitcast[DType.uint64](value) >> 63 != 0:
            return "minusSign"
        return "plusSign"
    if id == 8 and unit:
        return "unit"
    var kinds: List[String] = [
        "integer", "fraction", "decimal", "exponentSeparator", "exponentMinusSign", "exponentInteger",
        "group", "currency", "percentSign", "permilleSign", "", "unit", "compact", "approximatelySign",
    ]
    if id >= len(kinds):
        raise invalid("Unknown formatted number field")
    return kinds[id]


# Number ranges and grouping separators overlap the underlying numeric fields.
# Split at each field edge and let the innermost number field own its text.
def number_parts[prefix: StaticString](
    result: Formatter, start: Float64, end: Float64, unit: Optional[String]
) raises -> NativeParts:
    ref service = result.service.get()
    var value = result_value[prefix](result)
    var positions = fields(service, value)
    var text = formatted(service, value)
    var output = List[Part]()
    var at = 0
    while at < len(text):
        var stop = len(text)
        var owner = -1
        var width = stop + 1
        var side = -1
        for i in range(len(positions)):
            ref pos = positions[i]
            if pos.category != 2 and pos.category != 4098:
                continue
            if pos.start > at:
                stop = min(stop, pos.start)
            elif pos.end > at:
                stop = min(stop, pos.end)
                if pos.category == 4098:
                    side = pos.id
                elif pos.end - pos.start < width:
                    owner = pos.id
                    width = pos.end - pos.start
        var source: Optional[String] = None
        if prefix == "unumrf":
            source = String("startRange" if side == 0 else "endRange" if side == 1 else "shared")
        var relative: Optional[String] = None
        if owner >= 0 and prefix == "ureldatefmt":
            relative = unit.copy()
        var kind = _kind(owner, Bool(unit), end if side == 1 else start)
        output.append(Part(kind^, utf8(service.uc, text[at:stop]), relative^, source^))
        at = stop
    return NativeParts(ArcPointer(output^))


def _number_text[prefix: StaticString](result: Formatter) raises -> String:
    ref service = result.service.get()
    return utf8(service.uc, formatted(service, result_value[prefix](result)))


def nativeFormatNumber(handle: NativeNumber, value: Float64) raises -> String:
    ref result = handle.data[].format(value)
    # Ask ICU for text directly. The formatted result remains live for
    # the full conversion, including a retry for longer output.
    var read = handle.data[].calls[].unumf_resultToString
    var units = Array[UInt16, 64](fill=0)
    var status = Int32(0)
    # ICU receives the offset into live storage with the remaining length.
    var length = read(result.address, units.unsafe_ptr(), Int32(64), Pointer(to=status))
    if status == 15:
        return _number_text["unumf"](result)
    checked(status, "Reading formatted number")
    if length < 0 or length > 64:
        raise invalid("Invalid formatted number length")
    for i in range(Int(length)):
        if units[i] > 127:
            return _number_text["unumf"](result)
    var text = String()
    text.resize(Int(length))
    for i in range(Int(length)):
        text.unsafe_ptr_mut()[unsafe_offset=i] = UInt8(units[i])
    return text^


def nativeFormatRange(handle: NativeNumber, start: Float64, end: Float64) raises -> String:
    return _number_text["unumrf"](handle.data[].interval(start, end))


def nativeRender(handle: NativeNumber, value: Float64, unit: Bool) raises -> NativeParts:
    var label: Optional[String] = None
    if unit:
        label = String()
    return number_parts["unumf"](handle.data[].format(value), value, value, label)


def nativeRange(handle: NativeNumber, start: Float64, end: Float64, unit: Bool) raises -> NativeParts:
    var label: Optional[String] = None
    if unit:
        label = String()
    return number_parts["unumrf"](handle.data[].interval(start, end), start, end, label)


def nativeUnitName(unit: String) raises:
    from .values import validate_unit
    validate_unit(unit)


def nativeDecimal(service: NativeIntl, locale: String, spec: String, value: String) raises -> NativeParts:
    ref calls = _calls()[]
    var formatter = _formatter(calls, service, locale, spec, False)
    return _decimal_parts(formatter, value)


def _decimal_parts(formatter: Formatter, value: String) raises -> NativeParts:
    var write = _calls()[].unumf_formatDecimal
    var result = result_owner["unumf"](formatter.service)
    var status = Int32(0)
    # unumf_formatDecimal needs the address of value for the call.
    write(formatter.address, value.as_bytes().unsafe_ptr(), bytes_for(value), result.address, Pointer(to=status))
    checked(status, "Formatting decimal")
    # Only the sign is needed to label number parts. The digits stay decimal.
    var sign = Float64(-1 if value.startswith("-") else 1)
    return number_parts["unumf"](result, sign, sign, None)
