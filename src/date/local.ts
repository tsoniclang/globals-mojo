// Shared local calendar. The host decides only which offset applies.
import { daysFrom, floorDiv, Moment, momentOf } from "./calendar";

export function localMoment(milliseconds: int64, offsetSeconds: int32): Moment {
    return momentOf(milliseconds + int64(offsetSeconds) * 1000);
}

export function wallMilliseconds(parts: Slice<int32>): int64 {
    if (parts.count !== 7) throw new Error("ERR_INVALID_ARG_VALUE: Expected seven local date parts");
    const carry = floorDiv(int64(parts[1]), 12);
    const year = int64(parts[0]) + carry;
    if (year < -2147483648 || year > 2147483647) throw new Error("ERR_OUT_OF_RANGE: Date year");
    const month = int32(int64(parts[1]) - carry * 12 + 1);
    const seconds = (int64(parts[3]) * 60 + int64(parts[4])) * 60 + int64(parts[5]);
    const clock = seconds * 1000 + int64(parts[6]);
    const extra = floorDiv(clock, 86_400_000);
    const days = daysFrom(int32(year), month, parts[2]) + extra;
    // The zone can still bring an adjacent wall day into the Date range.
    if (days < -100_000_001 || days > 100_000_001) throw new Error("ERR_OUT_OF_RANGE: Date day");
    return days * 86_400_000 + (clock - extra * 86_400_000);
}
