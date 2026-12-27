import { Duration, DurationFormat, DurationFormatOptions } from "js:intl";

export function main(): void {
    let options = new DurationFormatOptions();
    options.style = "digital";
    const format = new DurationFormat("en-US", options);
    let value = new Duration();
    value.milliseconds = 2;
    value.nanoseconds = 9007199254740991;
    const text = format.format(value);
    if (text !== "0:00:9007199.256740991") throw new Error(text);
    let joined = "";
    for (const part of format.formatToParts(value)) joined += part.value;
    if (joined !== text) throw new Error("lost decimal digits in duration parts");
}
