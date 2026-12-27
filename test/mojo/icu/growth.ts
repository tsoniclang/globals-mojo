import { Segmenter, SegmenterOptions, ListFormat } from "js:intl";

function checkGraphemes(): void {
    let options = new SegmenterOptions();
    options.granularity = "grapheme";
    const segmenter = new Segmenter("en-US", options);
    const text = "😀e\u0301x";
    const segments = segmenter.segment(text);
    const entries = segments.toArray();
    if (entries.count !== 3) throw new Error("grapheme count");
    if (entries[0].index !== 0 || entries[0].segment !== "😀") throw new Error("emoji");
    if (entries[1].index !== 2 || entries[1].segment !== "e\u0301") throw new Error("combining");
    if (entries[2].index !== 4 || entries[2].segment !== "x") throw new Error("x");
    for (const entry of entries) {
        const start = text.at16(entry.index);
        if (start === null || text.offset16(start) !== entry.index) throw new Error("segment offset");
    }
    const combined = segments.containing(3);
    if (combined === null || combined.index !== 2 || combined.segment !== "e\u0301") throw new Error("containing 3");
    if (segments.containing(5) !== null) throw new Error("containing 5");
}

function checkListFormat(): void {
    const list = new ListFormat("en-US");
    let big = "😀";
    for (let i = 0; i < 14; i += 1) big += big;
    const second = "tail";
    let items: string[] = [];
    items.add(big);
    items.add(second);
    const formatted = list.format(items);
    if (!formatted.startsWith(big) || !formatted.endsWith(second)) {
        throw new Error("list contains");
    }
    const parts = list.formatToParts(items);
    let joined = "";
    for (const part of parts) {
        joined += part.value;
    }
    if (joined !== formatted) throw new Error("list parts");
}

export function main(): void {
    checkGraphemes();
    checkListFormat();
}
