from src.text.base64 import decodeText, decode_buffer, encode64, encodeBytes


def main() raises:
    var data: List[UInt8] = [251, 255, 255, 255, 1]
    if encodeBytes(Span(data), False) != "+////wE=" or encodeBytes(Span(data), True) != "-____wE":
        raise Error("encoded alphabet or padding")
    var out = List[UInt8]()
    if encode64(Span(data), True, False, out) != 3 or len(out) != 4:
        raise Error("incomplete triple")
    if encode64(Span(data)[3:], True, True, out) != 2 or String(unsafe_from_utf8=out) != "-____wE":
        raise Error("final partial triple")
    var mixed = List[UInt8]()
    decode_buffer("+!_ /__wE=more".as_bytes(), mixed)
    if mixed != data:
        raise Error("mixed Buffer alphabet")
    var partial = List[UInt8]()
    decode_buffer("AAAAB".as_bytes(), partial)
    if len(partial) != 3:
        raise Error("incomplete sextet")
    var bad: List[String] = ["A", "QQ=", "QQ==", "QQ ", "Q Q", "QQ\n", "+w", "/w", "QR", "QUJ"]
    for invalid in bad:
        if decodeText(invalid, True):
            raise Error("accepted invalid Base64url " + invalid)
    var decoded = decodeText("-____wE", True)
    if not decoded or decoded.value() != data:
        raise Error("strict Base64url")
    if Bool(decodeText("-____wE", False)) or not decodeText(" Q R = = ", False):
        raise Error("forgiving Base64")
