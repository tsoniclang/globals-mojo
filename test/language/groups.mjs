// One program for each part, and what Node gives for the same inputs.
import { changes, pairs } from "./urls.mjs";

const literal = value => value === null ? "null" : JSON.stringify(value);
const calls = (inputs, call) => inputs.map(input => `    ${call(input)};`).join("\n");

function program(imports, helpers, inputs, call) {
    return `${imports}
import { console } from "./console";
${helpers}
export function main(): void {
${calls(inputs, call)}
}
`;
}

// Node gives `error` where the call throws.
function attempt(make) {
    try {
        return make();
    } catch {
        return "error";
    }
}

const shown = number => number === null || number !== number ? "null" : Object.is(number, -0) ? "-0" : `${number}`;

const urlParse = {
    name: "url parse",
    inputs: pairs,
    program: program(
        `import { parseUrl } from "./url/parser";
import { originText, serialize } from "./url/record";`,
        `function show(input: string, base: string | null): void {
    let from = parseUrl(base ?? "", null);
    const record = base === null ? parseUrl(input, null) : from === null ? null : parseUrl(input, from);
    if (record === null) console.log("fail");
    else console.log(serialize(record, record.query));
}`, pairs, ([input, base]) => `show(${literal(input)}, ${literal(base)})`),
    expected: ([input, base]) => {
        try {
            return new URL(input, base ?? undefined).href.replaceAll("\n", " ");
        } catch {
            return "fail";
        }
    }
};

const urlSet = {
    name: "url setters",
    inputs: changes,
    program: program(
        `import { parseUrl } from "./url/parser";
import { serialize } from "./url/record";
import { setHash, setHost, setPassword, setPathname, setPort, setProtocol, setUsername } from "./url/setters";`,
        `function show(start: string, name: string, value: string): void {
    let record = parseUrl(start, null);
    if (record === null) return;
    if (name === "protocol") setProtocol(record, value);
    if (name === "username") setUsername(record, value);
    if (name === "password") setPassword(record, value);
    if (name === "host") setHost(record, value, false);
    if (name === "hostname") setHost(record, value, true);
    if (name === "port") setPort(record, value);
    if (name === "pathname") setPathname(record, value);
    if (name === "hash") setHash(record, value);
    console.log(serialize(record, record.query));
}`, changes.filter(change => change[1] !== "search"), change => `show(${change.map(literal).join(", ")})`),
    expected: ([start, name, value]) => {
        const url = new URL(start);
        url[name] = value;
        return url.href;
    }
};
urlSet.inputs = changes.filter(change => change[1] !== "search");

const queries = [
    "", "a=1", "?a=1&b=2", "a=1&a=2&&b", "=v", "a=b=c", "a+b=c+d", "%41=%e2%82%ac", "x=%zz&y=%", "é=😃",
    "z=1&a=2&m=3&a=4", "\uffff=1&😃=2&a=3", " =*-._~!'()", "%C3=%80"
];

const query = {
    name: "query",
    inputs: queries,
    program: program(
        `import { parseForm, writeForm } from "./url/query";
import { sortByName } from "./url/list";`,
        `function show(input: string): void {
    const rest = input.start.after("?");
    let list = parseForm(rest === null ? input : input.slice(rest));
    const written = writeForm(list);
    sortByName(list);
    console.log(written + " | " + writeForm(list));
}`, queries, input => `show(${literal(input)})`),
    expected: input => {
        const params = new URLSearchParams(input);
        const written = params.toString();
        params.sort();
        return `${written} | ${params.toString()}`;
    }
};

const texts = [
    "", "abc", "a b;,/?:@&=+$#-_.!~*'()", "\"<>\\^`{|}[]%", "café € 😃", "%41%2F%23%3F%c3%a9", "%", "%4", "%zz",
    "%C3", "%80", "%ED%A0%80", "%u0041%uD83D%uDE03", "%u00", "a%u20ACb", "\u0000\u00ff", "SGVsbG8=", "SGVsbG8",
    " SG VsbG8= ", "QQ==", "QQ=", "Q", "QUJD", "QUJ=D", "@@@@", "-_-_"
];
const operations = ["encodeURI", "decodeURI", "escape", "unescape", "btoa", "atob"];
const conversions = operations.flatMap(name => texts.map(text => [name, text]));

const core = {
    name: "uri and base64",
    inputs: conversions,
    program: program(
        `import { atob, btoa, decodeURI, encodeURI, escape, unescape } from "./core";`,
        `function show(name: string, text: string): void {
    try {
        let result = "";
        if (name === "encodeURI") result = encodeURI(text);
        if (name === "decodeURI") result = decodeURI(text);
        if (name === "escape") result = escape(text);
        if (name === "unescape") result = unescape(text);
        if (name === "btoa") result = btoa(text);
        if (name === "atob") result = atob(text);
        console.log(result.split("\\n").join(" "));
    } catch {
        console.log("error");
    }
}`, conversions, pair => `show(${pair.map(literal).join(", ")})`),
    expected: ([name, text]) => attempt(() => globalThis[name](text).replaceAll("\n", " "))
};

const numbers = [
    "", " ", "1", "-1", "+1.5", "  \t\n 3.25abc", "\ufeff7", ".5", "5.", "-.5e2", ".", "-", "e5", "1e", "1e+", "1e-2x",
    "Infinity", "-Infinityx", "+infinity", "NaN", "0x1A", "-0", "-0.0", "1e400", "-1e400", "1e-400", "-1e-400",
    "0e999999999999", "000.000123e3", "123456789012345678", "9007199254740993", "-0x10", "077", "101", "zZ", "12px"
];
const radixes = [null, 0, 2, 8, 10, 16, 36, 1, 37, -2];

const floats = {
    name: "parseFloat",
    inputs: numbers,
    program: program(`import { parseFloat } from "./core";`,
        `function show(text: string): void {
    const value = parseFloat(text);
    if (value === null) console.log("null");
    else console.log(\`\${value}\`);
}`, numbers, text => `show(${literal(text)})`),
    expected: text => shown(parseFloat(text))
};

// Numbers above 2^53 are left out, because Node rounds them.
const integerInputs = numbers.filter(text => !/^\d{16,}$/.test(text)).flatMap(text => radixes.map(radix => [text, radix]));

const integers = {
    name: "parseInt",
    inputs: integerInputs,
    program: program(`import { parseInt } from "./core";`,
        `function show(text: string, radix: int32 | null): void {
    try {
        const value = radix === null ? parseInt(text) : parseInt(text, radix);
        if (value === null) console.log("null");
        else console.log(\`\${value}\`);
    } catch {
        console.log("too large");
    }
}`, integerInputs, ([text, radix]) => `show(${literal(text)}, ${literal(radix)})`),
    expected: ([text, radix]) => {
        const value = parseInt(text, radix ?? undefined);
        if (value !== value) return "null";
        // int64 has no number above 2^63, which parseInt of Node rounds to a float.
        return Math.abs(value) >= 2 ** 63 ? "too large" : `${BigInt(value === 0 ? 0 : value)}`;
    }
};

const bytes = [
    [], [0x41], [0xc3, 0xa9], [0xc3], [0xc3, 0x41], [0x80, 0xbf], [0xc0, 0xaf], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80],
    [0xf4, 0x90, 0x80, 0x80], [0xf0, 0x9f, 0x98, 0x83], [0xf0, 0x9f, 0x98], [0xe2, 0x82, 0x41], [0xff, 0xfe], [0xef, 0xbb, 0xbf, 0x41],
    [0xff, 0xfe, 0x41, 0x00], [0xfe, 0xff, 0x00, 0x41], [0x3d, 0xd8, 0x03, 0xde], [0x3d, 0xd8, 0x41, 0x00], [0x03, 0xde], [0x41, 0x00, 0x42],
    [0xd8, 0x3d, 0xde, 0x03], [0x80, 0x81, 0x9f, 0xa0, 0xff]
];
const decodings = ["utf-8", "utf-16le", "utf-16be", "windows-1252"].flatMap(label => bytes.map(list => [label, list]));
// The bytes are given in two pieces, to check that a decoder keeps what is unfinished.
const decoding = {
    name: "decoders",
    inputs: decodings,
    program: program(
        `import { decodeUtf8, finishUtf8, Utf8State } from "./text/utf8";
import { decodeUtf16, finishUtf16, Utf16State } from "./text/utf16";
import { decodeWindows1252 } from "./text/singlebyte";`,
        `function show(label: string, input: Slice<uint8>): void {
    let first = new Utf8State();
    let wide = new Utf16State();
    let out: uint8[] = [];
    const middle = input.count / 2;
    if (label === "utf-8") {
        decodeUtf8(first, input.slice(0, middle), false, out);
        decodeUtf8(first, input.slice(middle), false, out);
        finishUtf8(first, false, out);
    } else if (label === "windows-1252") {
        decodeWindows1252(input, out);
    } else {
        decodeUtf16(wide, input.slice(0, middle), label === "utf-16be", false, out);
        decodeUtf16(wide, input.slice(middle), label === "utf-16be", false, out);
        finishUtf16(wide, false, out);
    }
    let codes: string[] = [];
    const text = string.fromBytes(out);
    if (text !== null) for (const c of text) codes.add(\`\${c}\`);
    console.log(codes.join(" "));
}`, decodings, ([label, list]) => `show(${literal(label)}, [${list.join(", ")}])`),
    expected: ([label, list]) => [...new TextDecoder(label, { ignoreBOM: true }).decode(new Uint8Array(list))].map(c => c.codePointAt(0)).join(" ")
};

const rooms = [["", 4], ["abc", 2], ["é€😃", 1], ["é€😃", 5], ["é€😃", 8], ["é€😃", 9], ["é€😃", 20]];

const encoder = {
    name: "encodeInto",
    inputs: rooms,
    program: program(`import { TextEncoder } from "./text";`,
        `function show(text: string, room: uint32): void {
    let bytes: uint8[] = [];
    bytes.resize(room, 0);
    const result = new TextEncoder().encodeInto(text, bytes);
    console.log(\`\${result.read} \${result.written}\`);
}`, rooms, ([text, room]) => `show(${literal(text)}, ${room})`),
    expected: ([text, room]) => {
        const { read, written } = new TextEncoder().encodeInto(text, new Uint8Array(room));
        return `${read} ${written}`;
    }
};

export const groups = [urlParse, urlSet, query, core, floats, integers, decoding, encoder];
