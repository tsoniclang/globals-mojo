from src.streams.compression import DeflateCodec, DeflateOptions, NativeCodec, nativeCodec, nativePut, nativeNext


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


def configured() raises:
    var options = DeflateOptions(15, False, False)
    options.level = 7
    options.memory = 3
    options.strategy = 1
    options.chunk = 64
    var dictionary: List[UInt8] = [1, 2, 3, 4]
    var encoder = DeflateCodec(options^)
    encoder.dictionary(Span(dictionary))
    var original = List[UInt8]()
    for i in range(4000):
        original.append(UInt8(i % 251))
    encoder.input.begin(len(original), True)
    var encoded = List[UInt8]()
    while True:
        var block = encoder.pull(Span(original), Span(dictionary), True)
        if not block:
            break
        if len(block.value()) > 64:
            raise Error("chunk size")
        encoded.extend(block.take())
    var config = DeflateOptions(15, True, False)
    config.chunk = 64
    var decoder = DeflateCodec(config^)
    decoder.input.begin(len(encoded), True)
    var decoded = List[UInt8]()
    while True:
        var block = decoder.pull(Span(encoded), Span(dictionary), True)
        if not block:
            break
        decoded.extend(block.take())
    if decoded != original:
        raise Error("dictionary round trip")
    var bad = DeflateCodec(DeflateOptions(15, True, False))
    bad.input.begin(len(encoded), True)
    try:
        _ = bad.pull(Span(encoded), Span(dictionary), False)
    except error:
        if String(error) == "Z_NEED_DICT: Missing dictionary":
            return
        raise error^
    raise Error("missing dictionary accepted")


# Exercise two live streams through the installed zlib. LLVM may export
# the same entry points with a different private stream layout.
def independent_streams() raises:
    var first = nativeCodec(31, False)
    var second = nativeCodec(31, False)
    nativePut(first, [1, 2, 3], True)
    nativePut(second, [4, 5], True)
    if drain(second, "second") != gzip_member([4, 5]):
        raise Error("second gzip stream changed")
    if drain(first, "first") != gzip_member([1, 2, 3]):
        raise Error("first gzip stream changed")


def main() raises:
    independent_streams()
    configured()
    members()
    var original = List[UInt8]()
    for i in range(250000):
        original.append(UInt8(i % 251))
    check(31, original)
    check(15, original)
    check(-15, original)
