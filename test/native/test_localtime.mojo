# Read offsets and resolve normalized local wall times under the zone set by the runner.
from src.date import nativeLocalOffset, nativeLocalInstant, nativeToUTCString, nativeToString, nativeToTimeString


def main():
    var values: List[Int64] = [-3_000_000_000_000, -1, 0, 1_720_000_000_000, 1_710_037_800_000, 1_730_597_400_000]
    for instant in values:
        print(nativeLocalOffset(instant), nativeLocalInstant(instant))
        print(nativeToString(instant))
        print(nativeToTimeString(instant))
    print(nativeToUTCString(0))
