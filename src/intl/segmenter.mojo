from std.memory import ArcPointer
from .icu import International, NativeIntl, checked, invalid, utf16, utf8, terminated


@fieldwise_init
struct _Segment(Movable):
    var text: String
    var start: UInt32
    var word: Optional[Bool]


@fieldwise_init
struct NativeSegments(ImplicitlyCopyable, Identifiable):
    var entries: ArcPointer[List[_Segment]]

    def __is__(self, other: Self) -> Bool:
        return self.entries is other.entries


def _segments(
    service: International, locale: String, mode: Int32, units: List[UInt16]
) raises -> NativeSegments:
    ref uc = service.uc
    var open = uc.library[].get_function[Int]("ubrk_open" + uc.suffix)
    var close = uc.library[].get_function[NoneType]("ubrk_close" + uc.suffix)
    var advance = uc.library[].get_function[Int32]("ubrk_next" + uc.suffix)
    var rule = uc.library[].get_function[Int32]("ubrk_getRuleStatus" + uc.suffix)
    var tag = terminated(locale)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (tag, units).
    var breaks = open(mode, tag.as_bytes().unsafe_ptr(), units.unsafe_ptr(), Int32(len(units)), Pointer(to=status))
    checked(status, "Cannot segment text")
    if not breaks:
        raise invalid("Segmenter allocation")
    try:
        var entries = List[_Segment]()
        var first = 0
        while True:
            var end = Int(advance(breaks))
            if end == -1:
                break
            if end <= first or end > len(units):
                raise invalid("Invalid segment boundary")
            var word: Optional[Bool] = None
            if mode == 1:
                word = rule(breaks) >= 100
            var part = utf8(uc, Span(units)[first:end])
            entries.append(_Segment(part^, UInt32(first), word))
            first = end
        return NativeSegments(ArcPointer(entries^))
    finally:
        close(breaks)


def nativeSegments(services: NativeIntl, locale: String, granularity: String, text: String) raises -> NativeSegments:
    ref service = services.get()
    var mode = Int32(0 if granularity == "grapheme" else 1 if granularity == "word" else 3)
    return _segments(service, locale, mode, utf16(service.uc, text))


def nativeSegmentCount(values: NativeSegments) -> UInt32:
    return UInt32(len(values.entries[]))


def _checked(values: NativeSegments, index: UInt32) raises -> Int:
    if Int(index) >= len(values.entries[]):
        raise invalid("Invalid segment index")
    return Int(index)


def nativeSegmentText(values: NativeSegments, index: UInt32) raises -> String:
    return values.entries[][_checked(values, index)].text


def nativeSegmentStart(values: NativeSegments, index: UInt32) raises -> UInt32:
    return values.entries[][_checked(values, index)].start


def nativeSegmentWord(values: NativeSegments, index: UInt32) raises -> Optional[Bool]:
    return values.entries[][_checked(values, index)].word
