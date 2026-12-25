from std.ffi import external_call
from src.system.write import _masked, write_all, write_once

comptime SignalSet = Array[UInt64, 16]


def check(condition: Bool) raises:
    if not condition:
        raise Error("wrong code, pending signal or mask")


def pending() raises -> Bool:
    var signals = SignalSet(fill=0)
    check(external_call["sigpending", Int32](signals.unsafe_ptr()) == 0)
    return external_call["sigismember", Int32](signals.unsafe_ptr(), Int32(13)) == 1


def blocked() raises -> Bool:
    var signals = SignalSet(fill=0)
    var empty = SignalSet(fill=0)
    check(external_call["pthread_sigmask", Int32](Int32(0), empty.unsafe_ptr(), signals.unsafe_ptr()) == 0)
    return external_call["sigismember", Int32](signals.unsafe_ptr(), Int32(13)) == 1


def short_write() raises:
    var pair = Array[Int32, 2](fill=0)
    check(external_call["pipe2", Int32](pair.unsafe_ptr(), Int32(0o4000)) == 0)
    var data = String("x") * 1048576
    var vectors: Array[Int, 2] = [Int(data.as_bytes().unsafe_ptr()), data.byte_length()]
    var count = write_once(pair[1], Span(vectors), 1)
    check(count > 0 and count < data.byte_length())
    check(external_call["close", Int32](pair[0]) == 0)
    check(external_call["pwrite", Int](pair[1], data.as_bytes().unsafe_ptr(), Int(1), Int64(0)) == -1)
    check(external_call["__errno_location", Pointer[Int32, MutUntrackedOrigin]]()[] == 29)
    check(not pending() and not blocked())
    check(external_call["close", Int32](pair[1]) == 0)


def main() raises:
    short_write()
    var pair = Array[Int32, 2](fill=0)
    check(external_call["pipe", Int32](pair.unsafe_ptr()) == 0)
    var text = StaticString("write")
    var data = text.as_bytes()
    var vectors: Array[Int, 2] = [Int(data.unsafe_ptr()), len(data)]
    check(write_all(pair[1], data, True) == 0)
    check(_masked(pair[1], Span(vectors), 1) == 5)
    var result = Array[UInt8, 11](fill=0)
    check(external_call["read", Int](pair[0], result.unsafe_ptr(), UInt64(11)) == 11)
    check(String(from_utf8=Span(result)) == "write\nwrite")
    check(external_call["close", Int32](pair[0]) == 0)
    check(not blocked() and not pending())
    check(write_all(pair[1], data) == 32)
    check(_masked(pair[1], Span(vectors), 1) == -32)
    check(not blocked() and not pending())
    var mask = SignalSet(fill=0)
    var before = SignalSet(fill=0)
    check(external_call["sigaddset", Int32](mask.unsafe_ptr(), Int32(13)) == 0)
    check(external_call["pthread_sigmask", Int32](Int32(0), mask.unsafe_ptr(), before.unsafe_ptr()) == 0)
    check(_masked(pair[1], Span(vectors), 1) == -32)
    check(blocked() and not pending())
    check(external_call["raise", Int32](Int32(13)) == 0)
    check(pending())
    check(_masked(pair[1], Span(vectors), 1) == -32)
    check(blocked() and pending())
    var zero = Array[Int64, 2](fill=0)
    check(external_call["sigtimedwait", Int32](mask.unsafe_ptr(), Int(0), zero.unsafe_ptr()) == 13)
    check(external_call["pthread_sigmask", Int32](Int32(2), before.unsafe_ptr(), mask.unsafe_ptr()) == 0)
    check(external_call["close", Int32](pair[1]) == 0)
