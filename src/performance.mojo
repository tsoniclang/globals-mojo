# The clock and the timeline of performance. The design is docs/lld/performance.md.

from std.ffi import external_call

# The numbers of the clocks of Linux.
comptime _REALTIME: Int32 = 0
comptime _MONOTONIC: Int32 = 1
comptime _BOOTTIME: Int32 = 7
# `sysconf(_SC_CLK_TCK)`.
comptime _TICKS: Int32 = 2


@fieldwise_init
struct _Timespec(TrivialRegisterPassable):
    var seconds: Int64
    var nanoseconds: Int64


def _milliseconds(clock: Int32) -> Float64:
    var time = _Timespec(0, 0)
    # These clocks exist on every Linux and the pointer is valid, so the call cannot fail.
    _ = external_call["clock_gettime", Int32](clock, Pointer(to=time))
    return Float64(time.seconds) * 1000.0 + Float64(time.nanoseconds) / 1_000_000.0


def _age() raises -> Float64:
    """The milliseconds since the process started, from the start time in /proc, which counts ticks since the boot."""
    with open("/proc/self/stat", "r") as file:
        var text = file.read()
        # The name of the program is in parentheses and can contain anything, so the fields are counted after it.
        var fields = String(text[byte = text.rfind(")").value() + 2 :]).split(" ")
        var ticks = Float64(Int(String(fields[19])))
        var each = external_call["sysconf", Int](_TICKS)
        return _milliseconds(_BOOTTIME) - ticks * 1000.0 / Float64(each)


struct _Entry(Copyable, Movable):
    var name: String
    var kind: String
    var start: Float64
    var duration: Float64

    def __init__(out self, name: String, kind: String, start: Float64, duration: Float64):
        self.name = name
        self.kind = kind
        self.start = start
        self.duration = duration


struct Timeline(Defaultable, Movable):
    """The state of one thread: where its times begin and what was recorded."""

    var origin: Float64
    var realtime: Float64
    var entries: List[_Entry]

    def __init__(out self):
        var age = 0.0
        try:
            age = _age()
        except:
            # Without /proc the origin is the first use.
            age = 0.0
        self.origin = _milliseconds(_MONOTONIC) - age
        self.realtime = _milliseconds(_REALTIME) - age
        self.entries = List[_Entry]()


def nativeNow(mut timeline: Timeline) -> Float64:
    return _milliseconds(_MONOTONIC) - timeline.origin


def nativeTimeOrigin(mut timeline: Timeline) -> Float64:
    return timeline.realtime


def nativeRecord(mut timeline: Timeline, name: String, entryType: String, startTime: Float64, duration: Float64):
    timeline.entries.append(_Entry(name, entryType, startTime, duration))


def nativeCount(mut timeline: Timeline) -> UInt32:
    return UInt32(len(timeline.entries))


def nativeName(mut timeline: Timeline, index: UInt32) raises -> String:
    return timeline.entries[_checked(timeline, index)].name


def nativeType(mut timeline: Timeline, index: UInt32) raises -> String:
    return timeline.entries[_checked(timeline, index)].kind


def nativeStart(mut timeline: Timeline, index: UInt32) raises -> Float64:
    return timeline.entries[_checked(timeline, index)].start


def nativeDuration(mut timeline: Timeline, index: UInt32) raises -> Float64:
    return timeline.entries[_checked(timeline, index)].duration


def _checked(timeline: Timeline, index: UInt32) raises -> Int:
    if Int(index) >= len(timeline.entries):
        raise Error("ERR_OUT_OF_RANGE: no entry " + String(index))
    return Int(index)


def nativeClear(mut timeline: Timeline, entryType: String, var name: Optional[String]):
    var kept = List[_Entry]()
    for entry in timeline.entries:
        if entry.kind != entryType or (name and entry.name != name.value()):
            kept.append(entry.copy())
    timeline.entries = kept^
