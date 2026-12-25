import {
    IntlPart, NumberFormat, NumberFormatOptions, Collator, CollatorOptions,
    ListFormat, ListFormatOptions, DisplayNames, DisplayNamesOptions
} from "js:intl";

function joinParts(parts: Slice<IntlPart>): string {
    let text = "";
    for (const part of parts) { text += part.value; }
    return text;
}

function checkNumbers(): void {
    const number = new NumberFormat("en-US");
    const value = -1234567.5;
    const numberParts = number.formatToParts(value);
    const numberJoined = joinParts(numberParts);
    if (numberJoined !== number.format(value) || numberJoined !== "-1,234,567.5") throw new Error("number parts");
    let groups = 0;
    for (const part of numberParts) { if (part.type === "group") { groups += 1; } }
    if (groups !== 2) throw new Error("number groups");
    let currencyOptions = new NumberFormatOptions();
    currencyOptions.style = "currency"; currencyOptions.currency = "USD";
    const currency = new NumberFormat("en-US", currencyOptions);
    const rangeParts = currency.formatRangeToParts(1200.0, 4500.0);
    let hasStart = false;
    let hasEnd = false;
    for (const part of rangeParts) {
        const source = part.source ?? "";
        if (source === "startRange") { hasStart = true; }
        if (source === "endRange") { hasEnd = true; }
    }
    if (!hasStart || !hasEnd) throw new Error("range sources");
    let badCurrency = new NumberFormatOptions();
    badCurrency.style = "currency"; badCurrency.currency = "US$";
    let badCurrencyRejected = false;
    try { new NumberFormat("en-US", badCurrency); }
    catch (error) { badCurrencyRejected = error.message.startsWith("ERR_INVALID_ARG_VALUE:"); }
    if (!badCurrencyRejected) throw new Error("bad currency accepted");
}

export function main(): void {
    checkNumbers();
    let badLocaleRejected = false;
    try { new Collator("en_US"); }
    catch (error) {
        badLocaleRejected = true;
        if (error.message === "" || error.message.startsWith("ERR_INVALID_ARG_VALUE:")) throw new Error("bad locale error");
    }
    if (!badLocaleRejected) throw new Error("bad locale accepted");
    const collator = new Collator("en-US");
    if (collator.compare("e\u0301", "\u00e9") !== 0) throw new Error("accent compare");
    let numericOptions = new CollatorOptions();
    numericOptions.numeric = true;
    const numeric = new Collator("en-US", numericOptions);
    numericOptions.numeric = false;
    if (numeric.resolvedOptions().numeric !== true) throw new Error("options mutated");
    let listOptions = new ListFormatOptions();
    listOptions.type = "conjunction";
    const list = new ListFormat("en-US", listOptions);
    let words: string[] = [];
    words.add("a\u0000b"); words.add("c");
    const listParts = list.formatToParts(words);
    const listJoined = joinParts(listParts);
    if (listJoined !== list.format(words) || listJoined !== "a\u0000b and c") throw new Error("list nul");
    let displayOptions = new DisplayNamesOptions("region");
    displayOptions.fallback = "none";
    const display = new DisplayNames("en-US", displayOptions);
    const region = display.of("QZ");
    if (region !== null) throw new Error("region fallback");
}
