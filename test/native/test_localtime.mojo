# Local time in the zone of TZ, which the runner sets to Asia/Kolkata and then to America/New_York.

from date import nativeLocalOffset, nativeLocalToMilliseconds


def show(value: Optional[Int64]) -> String:
    return String(value.value()) if value else String("null")


def main():
    print(nativeLocalOffset(0), nativeLocalOffset(1_720_000_000_000))
    print(show(nativeLocalToMilliseconds(2024, 0, 1, 0, 0, 0, 0)))
    print(show(nativeLocalToMilliseconds(2024, 12, 1, 0, 0, 0, 0)))
    print(show(nativeLocalToMilliseconds(2024, 0, 0, 0, 0, 0, -1)))
    print(show(nativeLocalToMilliseconds(1969, 11, 31, 23, 59, 59, 999)))
    print(show(nativeLocalToMilliseconds(99, 0, 1, 12, 0, 0, 0)))
    print(show(nativeLocalToMilliseconds(2147483647, 0, 1, 0, 0, 0, 0)))
    print(show(nativeLocalToMilliseconds(275760, 11, 1, 0, 0, 0, 0)))
    print(show(nativeLocalToMilliseconds(2024, 0, 1, 0, 0, 2147483647, 2147483647)))
