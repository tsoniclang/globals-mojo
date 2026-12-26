# TextEncoder and TextDecoder

All of it is written in the language; there is no native file. A string of Mojo is UTF-8, so encoding copies bytes.

| File | Content |
| --- | --- |
| `text.ts` | Public exports |
| `text/codecs.ts` | `TextEncoder`, `TextEncodeIntoResult`, `TextDecoder`, `TextDecoderOptions`, `TextDecodeOptions` |
| `text/label.ts` | `encodingOf(label)`: `utf-8`, `utf-16le`, `utf-16be` or `windows-1252` for the labels of the Encoding Standard. For other labels it returns null and `text/codecs.ts` raises `ERR_INVALID_ARG_VALUE` |
| `text/utf8.ts`, `text/utf16.ts` | decoders that keep an unfinished character between two pieces; wrong input gives U+FFFD, or an error `ERR_ENCODING_INVALID` with `fatal` |
| `text/singlebyte.ts` | windows-1252 |

`TextEncodeIntoResult.read` counts the UTF-8 bytes consumed from the input. `written` counts bytes produced. Encoding stops before a partial character.

## TextDecoder

The default constructor selects UTF-8. Other overloads accept a label and optional settings.

```ts
export class TextDecoder {
    readonly encoding: string;
    readonly fatal: boolean;
    readonly ignoreBOM: boolean;
    constructor();
    constructor(label: string);
    constructor(label: string, options: TextDecoderOptions);
    decode(this: mut<TextDecoder>): string;
    decode(this: mut<TextDecoder>, input: Slice<uint8>): string;
    decode(this: mut<TextDecoder>, input: Slice<uint8>, options: TextDecodeOptions): string;
}
```

The object holds the state of the decoder of its encoding and whether a byte order mark has been seen. `decode` with `stream` keeps the state; without it, it ends the text and starts again.

Only the selected decoder keeps partial bytes. The first scalar of a
text decides whether there is a byte order mark. An empty piece or the
first half of that mark leaves the decision open. An end of input or
fatal decoding error resets both the pending bytes and that decision.
The same decoder is then ready for a new text.

At a UTF-8 character boundary, strip a complete initial mark when
required and pass the remaining slice to `string.fromBytes`. A valid
piece is validated once and copied as a whole. If a previous piece
ends inside a character or the new piece is incomplete or malformed,
use the streaming decoder with the original bytes. This preserves
replacement boundaries, fatal errors and split marks. Test an invalid
continuation between two valid pieces and a fatal error across calls.

### Clock and date text

`src/text/clock.mojo` supplies the real-time clock, the glibc calendar
record and the English date and time fields used by [Date](date.md)
and the Node HTTP Date header. UTC formatting has no locale dependency.
The operations use caller-owned buffers and no shared state.

### Files of text

- `src/text.ts`
- `src/text/__init__.mojo`
- `src/text/base64.mojo`
- `src/text/base64.rules.json`
- `src/text/base64.ts`
- `src/text/clock.mojo`
- `src/text/codecs.ts`
- `src/text/cstring.mojo`
- `src/text/hex.ts`
- `src/text/join.mojo`
- `src/text/join.rules.json`
- `src/text/join.ts`
- `src/text/label.ts`
- `src/text/singlebyte.ts`
- `src/text/utf16.ts`
- `src/text/utf8.ts`
