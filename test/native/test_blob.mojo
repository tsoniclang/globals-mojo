from src.fetch.blob import byteCount, byteRange, readBytes, storeBytes


def main() raises:
    var input = List[UInt8](length=1_000_000, fill=97)
    input[999_998] = 113
    var parent = storeBytes(Span(input), "application/octet-stream")
    input[999_998] = 49
    var suffix = byteRange(parent, 999_996, 1_000_000, "")
    var single = byteRange(suffix, 2, 3, "")
    if not (parent.data is single.data):
        raise Error("slice allocated another backing store")
    if byteCount(single) != 1 or readBytes(single)[0] != 113:
        raise Error("nested range changed")
    var result = readBytes(single)
    result[0] = 9
    if readBytes(single)[0] != 113:
        raise Error("read result changed storage")
