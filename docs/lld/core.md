# encodeURI, base64 and number parsing

`src/core.ts`, written in the language. It has no native file.

| Function | Behaviour |
| --- | --- |
| `encodeURI`, `decodeURI` | ECMAScript 19.2.6 on the UTF-8 bytes of a string; malformed percent escapes or invalid UTF-8 in decodeURI raise an ordinary error |
| `escape`, `unescape` | ECMAScript B.2.1, in UTF-16 units (`text/utf16`). Unrecognized escapes stay literal. An isolated surrogate raises an error |
| `btoa`, `atob` | base64 of the HTML standard: characters up to U+00FF; `atob` ignores ASCII space |
| `isNaN`, `isFinite` | of IEEE 754 |
| `parseFloat(text): float64 \| null` | the longest prefix that is a number; null without one |
| `parseInt(text, radix?): int64 \| null` | the same for whole numbers; radix 0 detects a leading 0x or 0X and otherwise means decimal. Explicit bases are 2 to 36. Missing digits or another base give null; a number outside of `int64` is an error with the prefix `ERR_OUT_OF_RANGE` |

Numeric prefixes skip ECMAScript whitespace and line terminators, including U+FEFF and excluding U+0085.
