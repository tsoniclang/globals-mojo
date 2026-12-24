# State on 2026-12-24

The work is paused. This page says where to continue.

## What is there

- The design: `HLD.md` and `lld/`.
- The files copied from `globals-js` 4745022c0: console, math, date, uri.
- Native Mojo: console, math, the clock and local time of `Date`, domain names (libidn2), performance.
- In the language: URI and base64 functions, number parsing, `TextEncoder`, the text decoders, the URL parser with its setters and query handling, performance.

## What was tested

`test/form.mjs`, `test/native.mjs` and `test/language.mjs` passed. After the change of `nativeLocalToMilliseconds` only the two Date programs were run again.

## What was not built or tested

- Nothing was built by the Mojo backend. The modules in the language were built for JavaScript only.
- `performance.ts` has static methods with one name, which the compiler refuses today. It was compiled only with the methods renamed, and never run.
- The `.rules.json` files have not been read by the backend.
- The public names have no test through `globals.ts`.

## What is missing and what it waits for

| Missing | Waits for |
| --- | --- |
| classes `URL`, `URLSearchParams`, `TextDecoder` (`lld/url.md`, `lld/text.md`) | several constructors in the compiler |
| `performance.ts` as it stands | the owner of the language on methods with one name |
| `date.ts` declaring the two functions of local time | `globals-js` (Codex) |
| further `console` and `Math` functions, constants, timers, `structuredClone` | declarations in `globals-js` |
| `crypto`, abort, events, `fetch`, streams, `WebSocket` | the corrected documents of the form |
| `Intl` | after everything else; then a decision on loading the versioned symbols of ICU |

The two declarations for `date.ts`:

```ts
declare function nativeLocalOffset(milliseconds: int64): int32;
declare function nativeLocalToMilliseconds(parts: Slice<int32>): int64 | null;
```

## Next

1. Copy the newer files of `globals-js`.
2. Write the three classes when the compiler has several constructors.
3. Build with the Mojo backend when it builds programs with libraries.
