from std.ffi import external_call
from std.sys.info import CompilationTarget
from src.system.errno import errno
from src.system.linux import _masked
from src.system.write import write_all, write_once

comptime _linux = CompilationTarget.is_linux()
comptime SignalSet = Array[UInt64, 16] if _linux else Array[UInt32, 1]
comptime BLOCK = Int32(0 if _linux else 1)
comptime RESTORE = Int32(2 if _linux else 3)


def check(condition: Bool) raises:
    if not condition:
        raise Error("wrong code, pending signal or mask")


def pending() raises -> Bool:
    var signals = SignalSet(fill=0)
    check(external_call["sigpending", Int32](signals.unsafe_ptr()) == 0)
    return (signals[0] & (1 << 12)) != 0


def blocked() raises -> Bool:
    var signals = SignalSet(fill=0)
    var empty = SignalSet(fill=0)
    check(external_call["pthread_sigmask", Int32](BLOCK, empty.unsafe_ptr(), signals.unsafe_ptr()) == 0)
    return (signals[0] & (1 << 12)) != 0


def short_write() raises:
    var pair = Array[Int32, 2](fill=0)
    comptime if _linux:
        check(external_call["pipe2", Int32](pair.unsafe_ptr(), Int32(0o4000)) == 0)
    else:
        check(external_call["pipe", Int32](pair.unsafe_ptr()) == 0)
        check(external_call["fcntl", Int32, num_fixed_args=2](pair[1], Int32(4), Int32(4)) == 0)
    var data = String("x") * 1048576
    var vectors: Array[Int, 2] = [Int(data.as_bytes().unsafe_ptr()), data.byte_length()]
    var count = write_once(pair[1], Span(vectors), 1)
    check(count > 0 and count < data.byte_length())
    check(external_call["close", Int32](pair[0]) == 0)
    check(external_call["pwrite", Int](pair[1], data.as_bytes().unsafe_ptr(), Int(1), Int64(0)) == -1)
    check(errno() == 29)
    check(not pending() and not blocked())
    check(external_call["close", Int32](pair[1]) == 0)


def protected_write(fd: Int32, vectors: Span[Int, _]) -> Int:
    comptime if _linux:
        return _masked(fd, vectors, 1)
    else:
        return write_once(fd, vectors, 1)


def main() raises:
    short_write()
    var pair = Array[Int32, 2](fill=0)
    check(external_call["pipe", Int32](pair.unsafe_ptr()) == 0)
    var text = StaticString("write")
    var data = text.as_bytes()
    var vectors: Array[Int, 2] = [Int(data.unsafe_ptr()), len(data)]
    check(write_all(pair[1], data, True) == 0)
    check(protected_write(pair[1], Span(vectors)) == 5)
    var result = Array[UInt8, 11](fill=0)
    check(external_call["read", Int](pair[0], result.unsafe_ptr(), UInt64(11)) == 11)
    check(String(from_utf8=Span(result)) == "write\nwrite")
    check(external_call["close", Int32](pair[0]) == 0)
    check(not blocked() and not pending())
    check(write_all(pair[1], data) == 32)
    check(protected_write(pair[1], Span(vectors)) == -32)
    check(not blocked() and not pending())
    var mask = SignalSet(fill=0)
    var before = SignalSet(fill=0)
    mask[0] = 1 << 12
    check(external_call["pthread_sigmask", Int32](BLOCK, mask.unsafe_ptr(), before.unsafe_ptr()) == 0)
    check(protected_write(pair[1], Span(vectors)) == -32)
    check(blocked() and not pending())
    check(external_call["raise", Int32](Int32(13)) == 0)
    check(pending())
    check(protected_write(pair[1], Span(vectors)) == -32)
    check(blocked() and pending())
    var number = Int32(0)
    check(external_call["sigwait", Int32](mask.unsafe_ptr(), Pointer(to=number)) == 0 and number == 13)
    check(external_call["pthread_sigmask", Int32](RESTORE, before.unsafe_ptr(), mask.unsafe_ptr()) == 0)
    check(external_call["close", Int32](pair[1]) == 0)
