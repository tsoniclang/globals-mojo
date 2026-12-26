from src.fetch.blob import byteCount, byteRange, readBytes, storeBytes


def main() raises:
    var input = List[UInt8](length=1_000_000, fill=97)
    input[999_998] = 113
    var address = Int(input.unsafe_ptr())
    var parent = storeBytes(input^, "application/octet-stream")
    if Int(parent.data[].unsafe_ptr()) != address:
        raise Error("storing an owned list copied the bytes")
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
