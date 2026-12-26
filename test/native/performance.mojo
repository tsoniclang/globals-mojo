# The timeline: times that advance, entries in order, and clearing by type and name.

from src.performance.clock import *
from tsonic_runtime.loop import Loop


def timeline_checks(mut loop: Loop) raises:
    var timeline = Timeline()
    var history = nativeTimeline(timeline)
    var observer = nativeObserver()
    var types: List[String] = ["mark"]
    nativeObserve(loop, timeline, observer, Span(types), False, False)
    nativeObserve(loop, timeline, observer, Span(types), False, False)
    nativeDisconnect(timeline, observer)
    var first = nativeNow(timeline)
    var second = nativeNow(timeline)
    print("now:", first >= 0.0 and first < 60_000.0 and second >= first)
    print("origin:", nativeTimeOrigin(timeline) > 1_767_225_600_000.0)
    nativeRecord(loop, timeline, "a", "mark", 1.0, 0.0, None)
    nativeRecord(loop, timeline, "b", "mark", 2.0, 0.0, String("two"))
    if nativeDetail(history, 0) or nativeDetail(history, 1).value() != "two":
        raise Error("optional detail")
    nativeRecord(loop, timeline, "a", "measure", 1.0, 3.0, None)
    nativeClear(timeline, "mark", String("a"))
    for i in range(Int(nativeCount(history))):
        var at = UInt32(i)
        print(nativeName(history, at), nativeType(history, at), nativeStart(history, at), nativeDuration(history, at))
    nativeClear(timeline, "mark", None)
    print(nativeCount(history))
    try:
        _ = nativeName(history, 7)
    except error:
        print(error)


def main() raises:
    var loop = Loop()
    try:
        timeline_checks(loop)
    finally:
        try:
            loop^.end()
        except problem:
            raise Error(problem.text)
