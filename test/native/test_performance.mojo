# The timeline: times that advance, entries in order, and clearing by type and name.

from src.performance import *


def main() raises:
    var timeline = Timeline()
    var first = nativeNow(timeline)
    var second = nativeNow(timeline)
    print("now:", first >= 0.0 and first < 60_000.0 and second >= first)
    print("origin:", nativeTimeOrigin(timeline) > 1_767_225_600_000.0)
    nativeRecord(timeline, "a", "mark", 1.0, 0.0)
    nativeRecord(timeline, "b", "mark", 2.0, 0.0)
    nativeRecord(timeline, "a", "measure", 1.0, 3.0)
    nativeClear(timeline, "mark", String("a"))
    for i in range(Int(nativeCount(timeline))):
        var at = UInt32(i)
        print(nativeName(timeline, at), nativeType(timeline, at), nativeStart(timeline, at), nativeDuration(timeline, at))
    nativeClear(timeline, "mark", None)
    print(nativeCount(timeline))
    try:
        _ = nativeName(timeline, 7)
    except error:
        print(error)
