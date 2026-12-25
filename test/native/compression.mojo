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


def gzip_member(var data: List[UInt8]) raises -> List[UInt8]:
    var enc = nativeCodec(31, False)
    nativePut(enc, data^, True)
    return drain(enc, "gzip member")


def reject(var data: List[UInt8], members: Bool) raises:
    var decoder = nativeCodec(31, True, members)
    nativePut(decoder, data^, True)
    try:
        _ = drain(decoder, "bad block")
    except:
        return
    raise Error("accepted unexpected gzip suffix")


def members() raises:
    var first = gzip_member([7, 11])
    var second = gzip_member([13, 17, 19])
    var expected: List[UInt8] = [7, 11, 13, 17, 19]
    var joined = first.copy()
    joined.extend(Span(second))
    for offset in range(len(joined) + 1):
        var dec = nativeCodec(31, True, True)
        var left = List[UInt8]()
        left.extend(Span(joined)[:offset])
        var right = List[UInt8]()
        right.extend(Span(joined)[offset:])
        nativePut(dec, left^, False)
        var plain = drain(dec, "first part")
        nativePut(dec, right^, True)
        var rest = drain(dec, "second part")
        plain.extend(Span(rest))
        if plain != expected:
            raise Error("split member mismatch")
    var padded = nativeCodec(31, True, True)
    var zeros = joined.copy()
    zeros.append(0)
    zeros.append(1)
    nativePut(padded, zeros^, False)
    if drain(padded, "padded gzip") != expected:
        raise Error("padded member mismatch")
    nativePut(padded, [3], True)
    if nativeNext(padded):
        raise Error("output after zero padding")
    var garbage = joined.copy()
    garbage.append(3)
    garbage.append(4)
    reject(garbage^, True)
    var half = joined.copy()
    half.append(31)
    reject(half^, True)
    reject(joined^, False)


def main() raises:
    members()
    var original = List[UInt8]()
    for i in range(250000):
        original.append(UInt8(i % 251))
    check(31, original)
    check(15, original)
    check(-15, original)
