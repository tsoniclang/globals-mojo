# Build the entire wire frame once while the caller still owns the source.
def frame(opcode: UInt8, data: Span[UInt8, _], mask: Span[UInt8, _]) raises -> List[UInt8]:
    var length = len(data)
    if len(mask) != 4 or length > 0xffff_ffff - 14:
        raise Error("ERR_OUT_OF_RANGE: Invalid WebSocket frame size")
    var extra = 0 if length <= 125 else (2 if length <= 65535 else 8)
    var start = extra + 6
    # The header and payload together fill the reserved frame.
    var result = List[UInt8](unsafe_uninit_length=start + length)
    result[0] = opcode | 128
    result[1] = UInt8(128 + length) if extra == 0 else UInt8(254 if extra == 2 else 255)
    for i in range(extra):
        result[2 + i] = UInt8((length >> (8 * (extra - 1 - i))) & 255)
    for i in range(4):
        result[extra + 2 + i] = mask[i]
    var key = SIMD[DType.uint8, 32](0)
    comptime for i in range(32):
        key[i] = mask[i % 4]
    var end = length - length % 32
    var target = result.unsafe_ptr().unsafe_offset(start)
    for i in range(0, end, 32):
        var piece = data.unsafe_ptr().unsafe_load[width=32](i)
        target.unsafe_store(i, piece ^ key)
    for i in range(end, length):
        result[start + i] = data[i] ^ mask[i & 3]
    return result^
