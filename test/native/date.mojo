# The clock: after 2026 and never in the past of an earlier reading by more than a second.

from src.date import nativeNow


def main():
    var first = nativeNow()
    var second = nativeNow()
    print("after 2026:", first > 1_767_225_600_000)
    print("advances:", second >= first and second - first < 1000)
