from std.ffi import external_call
from std.time import perf_counter_ns


def format_decimal(handle: Int, value: Float64) raises -> String:
    var output = Array[UInt16, 64](fill=0)
    var status: Int32 = 0
    var width = external_call["unum_formatDouble_78", Int32](
        handle, value, output.unsafe_ptr(), Int32(64), Int(0), Pointer(to=status)
    )
    if status > 0 or width < 1 or width >= 64:
        raise Error("format")
    var data = List[UInt8](capacity=Int(width))
    for i in range(Int(width)):
        if output[i] > 127:
            raise Error("unexpected en-US digit")
        data.append(UInt8(output[i]))
    return String(unsafe_from_utf8=data)


def bench(name: String) raises -> Tuple[Int, Int]:
    var text = open("unicode", "r").read()
    var bytes = text.as_bytes()
    var status: Int32 = 0
    var handle = external_call["unum_open_78", Int](
        Int32(1), Int(0), Int32(0), "en_US\0".as_bytes().unsafe_ptr(), Int(0), Pointer(to=status)
    )
    if status > 0 or handle == 0:
        raise Error("number formatter")
    var total = 0
    var started = perf_counter_ns()
    if name == "encode":
        for i in range(1000):
            var data = List[UInt8](capacity=len(bytes))
            data.extend(text.as_bytes())
            if len(data) != len(bytes) or data[i] != bytes[i]:
                raise Error("encode")
            total += len(data)
    elif name == "decode":
        for _ in range(1000):
            if String(from_utf8=bytes) != text:
                raise Error("decode")
            total += 1
    elif name == "intl":
        for i in range(20000):
            var value = format_decimal(handle, Float64(i) + 0.25)
            if i == 1234 and value != "1,234.25":
                raise Error(value)
            total += len(value.as_bytes())
    else:
        raise Error("unknown web case")
    var elapsed = Int(perf_counter_ns() - started)
    external_call["unum_close_78", NoneType](handle)
    return (elapsed, total)
