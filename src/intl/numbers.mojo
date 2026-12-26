from std.math import isfinite, isnan
from std.memory import ArcPointer, bitcast
from .icu import NativeIntl, International, Formatter, checked, prepare, invalid, terminated, utf16, utf8, bytes_for
from .parts import Field, NativeParts, Part, fields, formatted, result_owner, result_value
from ..text.cstring import copied


def nativeCurrencyDigits(service: NativeIntl, code: String) raises -> Int32:
    ref uc = service.get().uc
    var digits = uc.library[].get_function[Int32]("ucurr_getDefaultFractionDigits" + uc.suffix)
    var name = utf16(uc, code)
    name.append(0)
    var status = Int32(0)
    # ucurr_getDefaultFractionDigits needs the address of name for the call.
    var count = digits(name.unsafe_ptr(), Pointer(to=status))
    checked(status, "Currency precision")
    return count


def _formatter(service: NativeIntl, locale: String, spec: String, pair: Bool) raises -> Formatter:
    ref lib = service.get()
    var id = terminated(locale)
    var skeleton = utf16(lib.uc, spec)
    var status = Int32(0)
    var close = String("unumrf_close" if pair else "unumf_close")
    prepare(lib, close)
    var address: Int
    if pair:
        var range = lib.data.get_function[Int]("unumrf_openForSkeletonWithCollapseAndIdentityFallback" + lib.uc.suffix)
        # Automatic affix collapse. Identical endpoints format as an approximation.
        # The native calls borrow addresses from live storage (skeleton, id).
        address = range(skeleton.unsafe_ptr(), Int32(len(skeleton)), Int32(0), Int32(2),
                        id.as_bytes().unsafe_ptr(), Int(0), Pointer(to=status))
    else:
        var number = lib.data.get_function[Int]("unumf_openForSkeletonAndLocale" + lib.uc.suffix)
        address = number(skeleton.unsafe_ptr(), Int32(len(skeleton)), id.as_bytes().unsafe_ptr(), Pointer(to=status))
    if status > 0 or not address:
        raise invalid("Invalid number format " + spec)
    return Formatter(service, address, close^)


struct Numbers(Movable):
    var single: Formatter
    var pair: Formatter
    var number_result: Formatter
    var range_result: Formatter

    def __init__(out self, service: NativeIntl, locale: String, spec: String) raises:
        self.single = _formatter(service, locale, spec, False)
        self.pair = _formatter(service, locale, spec, True)
        self.number_result = result_owner(service, "unumf")
        self.range_result = result_owner(service, "unumrf")

    def format(self, value: Float64) raises -> ref[self] Formatter:
        ref lib = self.single.service.get()
        var write = lib.data.get_function[NoneType]("unumf_formatDouble" + lib.uc.suffix)
        var status = Int32(0)
        write(self.single.address, value, self.number_result.address, Pointer(to=status))
        checked(status, "Formatting number")
        return self.number_result

    def interval(self, start: Float64, end: Float64) raises -> ref[self] Formatter:
        if isnan(start) or isnan(end):
            raise invalid("NaN range endpoint")
        ref lib = self.pair.service.get()
        var write = lib.data.get_function[NoneType]("unumrf_formatDoubleRange" + lib.uc.suffix)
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
def number_parts(
    result: Formatter, prefix: String, start: Float64, end: Float64, unit: Optional[String]
) raises -> NativeParts:
    ref service = result.service.get()
    var value = result_value(result, prefix)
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


def _number_text(result: Formatter, prefix: String) raises -> String:
    ref service = result.service.get()
    return utf8(service.uc, formatted(service, result_value(result, prefix)))


def nativeFormatNumber(handle: NativeNumber, value: Float64) raises -> String:
    ref result = handle.data[].format(value)
    ref service = result.service.get()
    # Ask ICU for text directly. The formatted result remains live for
    # the full conversion, including a retry for longer output.
    var read = service.data.get_function[Int32]("unumf_resultToString" + service.uc.suffix)
    var units = Array[UInt16, 64](fill=0)
    var status = Int32(0)
    # ICU receives the offset into live storage with the remaining length.
    var length = read(result.address, units.unsafe_ptr(), Int32(64), Pointer(to=status))
    if status == 15:
        return _number_text(result, "unumf")
    checked(status, "Reading formatted number")
    if length < 0 or length > 64:
        raise invalid("Invalid formatted number length")
    for i in range(Int(length)):
        if units[i] > 127:
            return _number_text(result, "unumf")
    var text = String()
    text.resize(Int(length))
    for i in range(Int(length)):
        text.unsafe_ptr_mut()[unsafe_offset=i] = UInt8(units[i])
    return text^


def nativeFormatRange(handle: NativeNumber, start: Float64, end: Float64) raises -> String:
    return _number_text(handle.data[].interval(start, end), "unumrf")


def nativeRender(handle: NativeNumber, value: Float64, unit: Bool) raises -> NativeParts:
    var label: Optional[String] = None
    if unit:
        label = String()
    return number_parts(handle.data[].format(value), "unumf", value, value, label)


def nativeRange(handle: NativeNumber, start: Float64, end: Float64, unit: Bool) raises -> NativeParts:
    var label: Optional[String] = None
    if unit:
        label = String()
    return number_parts(handle.data[].interval(start, end), "unumrf", start, end, label)


def nativeUnitName(unit: String) raises:
    from .values import validate_unit
    validate_unit(unit)


def nativeDecimal(service: NativeIntl, locale: String, spec: String, value: String) raises -> NativeParts:
    ref lib = service.get()
    var formatter = _formatter(service, locale, spec, False)
    var write = lib.data.get_function[NoneType]("unumf_formatDecimal" + lib.uc.suffix)
    var result = result_owner(service, "unumf")
    var status = Int32(0)
    # unumf_formatDecimal needs the address of value for the call.
    write(formatter.address, value.as_bytes().unsafe_ptr(), bytes_for(value), result.address, Pointer(to=status))
    checked(status, "Formatting decimal")
    # Only the sign is needed to label number parts. The digits stay decimal.
    var sign = Float64(-1 if value.startswith("-") else 1)
    return number_parts(result, "unumf", sign, sign, None)
