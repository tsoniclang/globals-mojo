from src.streams.brotli import BrotliDecoder


def collect(mut decoder: BrotliDecoder, mut plain: List[UInt8]) raises:
    while True:
        var block = decoder.next()
        if not block:
            return
        var part = block.take()
        if len(part) == 0 or len(part) > 2:
            raise Error("Brotli chunk length")
        plain.extend(Span(part))


def truncated_error(mut decoder: BrotliDecoder) raises -> String:
    try:
        _ = decoder.next()
    except problem:
        if "Incomplete" not in String(problem):
            raise problem^
        return String(problem)
    raise Error("accepted truncated Brotli stream")


def main() raises:
    var packed: List[UInt8] = [11, 3, 128, 100, 101, 99, 111, 100, 101, 100, 3]
    var decoder = BrotliDecoder(2)
    var plain = List[UInt8]()
    var first = List[UInt8]()
    first.extend(Span(packed)[:6])
    var second = List[UInt8]()
    second.extend(Span(packed)[6:])
    decoder.put(first^, False)
    collect(decoder, plain)
    decoder.put(second^, True)
    collect(decoder, plain)
    if decoder.next():
        raise Error("Brotli next after end")
    if String(unsafe_from_utf8=plain) != "decoded":
        raise Error("Brotli split input")
    var strict = BrotliDecoder(16)
    var trailing = packed.copy()
    trailing.append(0)
    strict.put(trailing^, True)
    var failed = False
    try:
        _ = strict.next()
    except problem:
        if "Unexpected bytes" not in String(problem):
            raise problem^
        failed = True
    if not failed:
        raise Error("Web decoder accepted trailing bytes")
    var truncated = BrotliDecoder(16)
    packed.shrink(10)
    truncated.put(packed^, True)
    var message = truncated_error(truncated)
    if truncated_error(truncated) != message:
        raise Error("truncated Brotli error did not repeat")
