"""The output channels and state of js:globals console."""

from std.ffi import external_call
from .pipe import write_all


struct ConsoleState(Defaultable, Movable):
    var counts: Dict[String, Int]
    var timers: Dict[String, Int64]
    var depth: Int

    def __init__(out self):
        self.counts = {}
        self.timers = {}
        self.depth = 0


def _line(descriptor: Int32, text: String) raises:
    var code = write_all(descriptor, text.as_bytes(), True)
    if code:
        var address = external_call["strerrorname_np", Int](code)
        if address == 0:
            raise Error("E", code, ": write")
        var name = Pointer[UInt8, ImmUnsafeAnyOrigin](unsafe_from_address=address)
        raise Error(String(unsafe_from_utf8_ptr=name), ": write")


def _print(state: ConsoleState, descriptor: Int32, text: String) raises:
    if state.depth == 0:
        _line(descriptor, text)
        return
    var pad = String("  ") * state.depth
    _line(descriptor, pad + text.replace("\n", "\n" + pad))


def nativeLog(mut state: ConsoleState, text: String) raises:
    _print(state, 1, text)


def nativeError(mut state: ConsoleState, text: String) raises:
    _print(state, 2, text)


def nativeWarn(mut state: ConsoleState, text: String) raises:
    _print(state, 2, text)


def nativeInfo(mut state: ConsoleState, text: String) raises:
    _print(state, 1, text)


def nativeDebug(mut state: ConsoleState, text: String) raises:
    _print(state, 1, text)


def _trace(state: ConsoleState, header: String) raises:
    var frames = Array[Int, 64](fill=0)
    var count = external_call["backtrace", Int32](frames.unsafe_ptr(), Int32(64))
    var trace = header
    for i in range(Int(count)):
        trace += String("\n    at ", frames[i])
    _print(state, 2, trace)


def nativeTrace(mut state: ConsoleState, text: String) raises:
    _trace(state, "Trace: " + text)


def nativeTraceEmpty(mut state: ConsoleState) raises:
    _trace(state, "Trace")


def nativeAssert(mut state: ConsoleState, condition: Bool) raises:
    if not condition:
        _print(state, 2, "Assertion failed")


def nativeAssertText(mut state: ConsoleState, condition: Bool, text: String) raises:
    if not condition:
        _print(state, 2, "Assertion failed: " + text)


def nativeCountLabel(mut state: ConsoleState, label: String) raises:
    var current = state.counts.get(label, 0) + 1
    state.counts[label] = current
    _print(state, 1, String(label, ": ", current))


def nativeCount(mut state: ConsoleState) raises:
    nativeCountLabel(state, "default")


def nativeCountResetLabel(mut state: ConsoleState, label: String) raises:
    if label in state.counts:
        state.counts[label] = 0
    else:
        _print(state, 2, String("Warning: Count for '", label, "' does not exist"))


def nativeCountReset(mut state: ConsoleState) raises:
    nativeCountResetLabel(state, "default")


def _now() -> Int64:
    var time = Array[Int64, 2](fill=0)
    _ = external_call["clock_gettime", Int32](Int32(1), time.unsafe_ptr())
    return time[0] * 1_000_000_000 + time[1]


def nativeTimeLabel(mut state: ConsoleState, label: String) raises:
    if label in state.timers:
        _print(state, 2, String("Warning: Label '", label, "' already exists for console.time()"))
    else:
        state.timers[label] = _now()


def nativeTime(mut state: ConsoleState) raises:
    nativeTimeLabel(state, "default")


def _elapsed(mut state: ConsoleState, label: String, end: Bool) raises:
    var start = state.timers.get(label, -1)
    if start < 0:
        var method = String("timeEnd") if end else String("timeLog")
        _print(state, 2, String("Warning: No such label '", label, "' for console.", method, "()"))
        return
    var elapsed = _now() - start
    if end:
        _ = state.timers.pop(label)
    var micros = (elapsed + 500) // 1000
    var fraction = String(micros % 1000)
    var line = String(label, ": ", micros // 1000)
    if micros % 1000:
        line += "." + String("0") * (3 - fraction.byte_length()) + fraction
    _print(state, 1, line + "ms")


def nativeTimeLogLabel(mut state: ConsoleState, label: String) raises:
    _elapsed(state, label, False)


def nativeTimeLog(mut state: ConsoleState) raises:
    _elapsed(state, "default", False)


def nativeTimeEndLabel(mut state: ConsoleState, label: String) raises:
    _elapsed(state, label, True)


def nativeTimeEnd(mut state: ConsoleState) raises:
    _elapsed(state, "default", True)


def nativeGroup(mut state: ConsoleState, text: String) raises:
    _print(state, 1, text)
    state.depth += 1


def nativeGroupEmpty(mut state: ConsoleState):
    state.depth += 1


def nativeGroupCollapsed(mut state: ConsoleState, text: String) raises:
    nativeGroup(state, text)


def nativeGroupCollapsedEmpty(mut state: ConsoleState):
    state.depth += 1


def nativeGroupEnd(mut state: ConsoleState):
    if state.depth:
        state.depth -= 1


def nativeDir(mut state: ConsoleState, text: String) raises:
    var quote = String("'")
    if "'" in text:
        if '"' not in text:
            quote = '"'
        elif "\x60" not in text and "$" not in text:
            quote = "\x60"
    var shown = text.replace("\\", "\\\\").replace(quote, "\\" + quote)
    shown = shown.replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t")
    _print(state, 1, quote + shown + quote)
