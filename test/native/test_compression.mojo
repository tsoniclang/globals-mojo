from src.streams.compression import NativeCodec, nativeCodec, nativePut, nativeNext


def drain(codec: NativeCodec, label: String) raises -> List[UInt8]:
    var result = List[UInt8]()
    while True:
        var piece = nativeNext(codec)
        if not piece:
            break
        ref chunk = piece.value()
        if len(chunk) == 0 or len(chunk) > 65536:
            raise Error(label)
        result.extend(Span(chunk))
    if nativeNext(codec):
        raise Error("extra block")
    return result^


def next_error(codec: NativeCodec) -> String:
    try:
        var piece = nativeNext(codec)
        if not piece:
            return "accepted"
        return ""
    except problem:
        return String(problem)


def check(window: Int32, original: List[UInt8]) raises:
    var enc = nativeCodec(window, False)
    var first = List[UInt8]()
    var second = List[UInt8]()
    first.extend(Span(original)[:125000])
    second.extend(Span(original)[125000:])
    nativePut(enc, first^, False)
    var packed = drain(enc, "compressed block")
    nativePut(enc, second^, True)
    var part = drain(enc, "compressed block")
    packed.extend(Span(part))
    var cut = List[UInt8]()
    cut.extend(Span(packed)[:len(packed) // 2])
    var dec = nativeCodec(window, True)
    nativePut(dec, packed^, True)
    var plain = drain(dec, "decompressed block")
    if len(plain) != len(original) or plain != original:
        raise Error("roundtrip mismatch")
    var bad = nativeCodec(window, True)
    nativePut(bad, cut^, True)
    var e1 = ""
    while e1 == "":
        e1 = next_error(bad)
    if e1 == "accepted":
        raise Error("truncated stream accepted")
    if next_error(bad) != e1:
        raise Error("truncated error changed")


def main() raises:
    var original = List[UInt8]()
    for i in range(250000):
        original.append(UInt8(i % 251))
    check(31, original)
    check(15, original)
    check(-15, original)
