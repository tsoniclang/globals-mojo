from src.websocket.frames import frame


def direct(data: List[UInt8], mask: List[UInt8]) -> List[UInt8]:
    var result = List[UInt8](capacity=len(data) + 14)
    result.append(130)
    var size = len(data)
    if size <= 125:
        result.append(UInt8(128 + size))
    elif size <= 65535:
        result.append(254)
        result.append(UInt8(size >> 8))
        result.append(UInt8(size & 255))
    else:
        result.append(255)
        for shift in range(56, -1, -8):
            result.append(UInt8((size >> shift) & 255))
    result.extend(Span(mask))
    for i in range(size):
        result.append(data[i] ^ mask[i % 4])
    return result^


def check(size: Int) raises:
    var bytes = List[UInt8](unsafe_uninit_length=size)
    for i in range(size):
        bytes[i] = UInt8(i & 255)
    var mask: List[UInt8] = [3, 5, 7, 11]
    var wire = frame(2, Span(bytes), Span(mask))
    var expected = direct(bytes, mask)
    if expected != wire:
        raise Error("WebSocket frame mismatch")


def main() raises:
    for size in [0, 1, 125, 126, 65535, 65536, 100_000_000]:
        check(size)
