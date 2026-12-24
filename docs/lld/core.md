# encodeURI, base64 and number parsing

`src/core.ts`, written in the language. It has no native file.

| Function | Behaviour |
| --- | --- |
| `encodeURI`, `decodeURI` | ECMAScript 19.2.6 on the UTF-8 bytes of a string; `URIError` cases are errors with the prefix `ERR_INVALID_URI` |
| `escape`, `unescape` | ECMAScript B.2.1, in units of UTF-16 (`text/utf16`) |
| `btoa`, `atob` | base64 of the HTML standard: characters up to U+00FF; `atob` ignores ASCII space |
| `isNaN`, `isFinite` | of IEEE 754 |
| `parseFloat(text): float64 \| null` | the longest prefix that is a number; null without one |
| `parseInt(text, radix?): int64 \| null` | the same for whole numbers; null without digits or with a radix outside of 2 to 36; a number outside of `int64` is an error with the prefix `ERR_OUT_OF_RANGE` |
