from src.text.join import joinBytes
from std.ffi import external_call


def elapsed() -> UInt:
    # Linux clock() counts process CPU time in microseconds, excluding preemption.
    return UInt(external_call["clock", Int]())


def check(result: List[UInt8]) raises:
    if len(result) != 100_000_000:
        raise Error("joined size")
    for i in range(10_000):
        if result[i * 10_000] != UInt8(i % 256) or result[i * 10_000 + 9_999] != UInt8(255 - i % 256):
            raise Error("joined chunk boundary")


def measure[blocks: Bool](parts: List[List[UInt8]]) raises -> UInt:
    var start = elapsed()
    var result: List[UInt8]
    comptime if blocks:
        result = joinBytes(Span(parts))
    else:
        # The previous collector appended bytes as they arrived, before it knew the total.
        result = List[UInt8]()
        for part in parts:
            for value in part:
                result.append(value)
    var spent = elapsed() - start
    check(result)
    return spent


def median(a: UInt, b: UInt, c: UInt) -> UInt:
    return max(min(a, b), min(max(a, b), c))


def main() raises:
    var parts = List[List[UInt8]]()
    if len(joinBytes(Span(parts))) != 0:
        raise Error("empty join")
    parts.append([1, 2])
    var single = joinBytes(Span(parts))
    parts[0][1] = 3
    var one: List[UInt8] = [1, 2]
    if single != one:
        raise Error("single input must be copied")
    parts.append([])
    parts.append([4])
    var many: List[UInt8] = [1, 3, 4]
    if joinBytes(Span(parts)) != many:
        raise Error("empty part in the middle")

    var large = List[List[UInt8]](capacity=10_000)
    for i in range(10_000):
        var part = List[UInt8](length=10_000, fill=UInt8(i % 256))
        part[9_999] = UInt8(255 - i % 256)
        large.append(part^)
    var joined = median(measure[True](large), measure[True](large), measure[True](large))
    var bytewise = median(measure[False](large), measure[False](large), measure[False](large))
    if joined * 4 >= bytewise * 3:
        raise Error("100 MB in 10,000 parts took at least 75% of the time of bytewise appends")
