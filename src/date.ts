// Owns the Date API: range checks, construction, accessors, and ISO conversion.
import { daysFrom, inRange, Moment, momentOf, millisecondsOf, weekday } from "./date/calendar";
import { parse, write } from "./date/iso";

declare function nativeNow(): int64;

export class Date {
    private milliseconds: int64;

    constructor(milliseconds: int64) {
        if (!inRange(milliseconds)) {
            throw new Error("Date is outside the supported range");
        }
        this.milliseconds = milliseconds;
    }

    static now(): int64 {
        return nativeNow();
    }

    static parse(text: string): int64 | null {
        return parse(text);
    }

    static UTC(
        year: int32,
        month: int32,
        day: int32,
        hours: int32,
        minutes: int32,
        seconds: int32,
        milliseconds: int32
    ): int64 | null {
        if (month < 0 || month > 11) return null;
        return millisecondsOf(new Moment(year, month + 1, day, hours, minutes, seconds, milliseconds));
    }

    getTime(): int64 {
        return this.milliseconds;
    }

    getUTCFullYear(): int32 {
        return momentOf(this.milliseconds).year;
    }

    getUTCMonth(): int32 {
        return momentOf(this.milliseconds).month - 1;
    }

    getUTCDate(): int32 {
        return momentOf(this.milliseconds).day;
    }

    getUTCDay(): int32 {
        const moment = momentOf(this.milliseconds);
        return weekday(daysFrom(moment.year, moment.month, moment.day));
    }

    getUTCHours(): int32 {
        return momentOf(this.milliseconds).hours;
    }

    getUTCMinutes(): int32 {
        return momentOf(this.milliseconds).minutes;
    }

    getUTCSeconds(): int32 {
        return momentOf(this.milliseconds).seconds;
    }

    getUTCMilliseconds(): int32 {
        return momentOf(this.milliseconds).milliseconds;
    }

    toISOString(): string {
        return write(this.milliseconds);
    }
}
