from src.streams.brotli import BrotliDecoder


def main() raises:
    var packed: List[UInt8] = [11, 3, 128, 100, 101, 99, 111, 100, 101, 100, 3]
    var decoder = BrotliDecoder(2, 7)
    var plain = List[UInt8]()
    for part in decoder.process(Span(packed)[:6], False):
        plain.extend(Span(part))
    for part in decoder.process(Span(packed)[6:], True):
        if len(part) > 2:
            raise Error("Brotli chunk over limit")
        plain.extend(Span(part))
    if String(unsafe_from_utf8=plain) != "decoded":
        raise Error("Brotli split input")
    var limited = BrotliDecoder(2, 6)
    var refused = False
    try:
        _ = limited.process(Span(packed)[:6], False)
        _ = limited.process(Span(packed)[6:], True)
    except problem:
        if "ERR_OUT_OF_RANGE" not in String(problem):
            raise problem^
        refused = True
    if not refused:
        raise Error("Brotli exceeded output limit")
    var truncated = BrotliDecoder(16, 7)
    try:
        _ = truncated.process(Span(packed)[:10], True)
    except problem:
        if "Incomplete" not in String(problem):
            raise problem^
        return
    raise Error("accepted truncated Brotli stream")
