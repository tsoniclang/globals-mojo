# High-level design

`globals-mojo` is the library `js:globals` for programs that are compiled with Mojo, on Linux. The names, types and meaning of its declarations are those of `globals-js`, which defines the form. This page and `lld/` describe only what belongs to the code for Mojo.

## 1. Rules

- The form is that of `globals-js`. A difference in a declaration is a defect, except where this page lists it in section 4.
- The code is native to Mojo and Linux. It uses `std` where `std` gives the right result, and otherwise the C library or a system library through `std.ffi`.
- A function that the language can express is written in the language. A native file has only what the language cannot do.
- No code runs when a module is loaded. State of a thread is a struct of a native file, which the backend keeps in its loop.
- Numbers follow Mojo and IEEE 754. Where `contract/cases` of `globals-js` fixes a result, that result holds. The last digits of the functions that are not exact, such as `sin`, can differ between platforms.

## 2. Files that are copied from globals-js

The files that are purely in the language, or that have only the form and `declare function`, are exact copies. `form.json` names the commit of `globals-js` and the paths. `scripts/take-form.mjs` takes them from that commit, and `test/form.mjs` compares every byte. A copied file is not edited here: the change is made in `globals-js` and taken again.

The script and the test find the repository in the folder that `FORM_SOURCE` names; without it, in `../globals-js`.

`src/globals.ts` is not copied, because it passes on the names of this library, which are more than those of the commit while the other modules are not in `globals-js` yet.

## 3. Directory structure

The complete list. A file is added here first.

    tsonic.json                name, targets, internal modules
    package.json               @tsonic/globals-mojo
    form.json                  the commit of globals-js and the copied files
    docs/
      HLD.md                   this file
      state.md                 where the work stands
      lld/                     console, math, date, uri, core, text, url, performance
    scripts/
      take-form.mjs            copies the files of form.json
    src/
      globals.ts               passes on every public name
      console.ts               copied
      console.mojo             output
      console.rules.json
      math.ts                  copied
      math.mojo                the functions of Math
      math.rules.json
      date.ts                  copied
      date/calendar.ts         copied
      date/iso.ts              copied
      date.mojo                the clock
      date.rules.json
      uri.ts                   copied
      core.ts                  encodeURI, decodeURI, escape, unescape, atob, btoa, parseFloat, parseInt, isNaN, isFinite
      text.ts                  TextEncoder, the options and results of text coding
      text/label.ts            the labels of encodings, for TextDecoder
      text/utf8.ts             decoding UTF-8 with replacement characters
      text/utf16.ts            decoding UTF-16, and UTF-16 units of a character
      text/singlebyte.ts       decoding windows-1252
      text/hex.ts              hexadecimal digits and percent escapes
      url/record.ts            the parts of a URL and their text
      url/parser.ts            scheme, relative URLs and files
      url/authority.ts         input, scheme, user, host and port
      url/path.ts              path, query and fragment
      url/setters.ts           the changes of a URL
      url/host.ts              hosts
      url/ipv4.ts              IPv4 addresses
      url/ipv6.ts              IPv6 addresses
      url/percent.ts           percent encoding sets
      url/query.ts             application/x-www-form-urlencoded
      url/list.ts              changes of a list of query entries
      url.mojo                 names of domains outside of ASCII (libidn2)
      url.rules.json
      performance.ts           performance and its entries
      performance.mojo         the clock and the timeline
      performance.rules.json
    test/
      form.mjs                 copied files against their commit
      native.mjs               builds the programs of test/native and runs them
      native/test_*.mojo       call the native files
      language.mjs             builds the modules in the language with tsonic-js and compares with Node
      language/groups.mjs      the programs and what Node gives
      language/urls.mjs        the inputs for URLs

## 4. Differences in the declarations

These are needed by the language and are reported to the owner of the form.

- A method that changes its object declares `this: mut<…>`: `TextDecoder.decode` and the setters of `URL` and `URLSearchParams`.
- `URL.searchParams` returns a loan of the object that the URL owns, `mut<URLSearchParams, this>`, not a second handle. A change through it is a change of the URL.
- `URLSearchParamsEntry`, `TextEncodeIntoResult` and `PerformanceEntry` have public constructors, because the library makes them in other files. Their fields are `readonly`.
- `structuredClone` needs `T extends Copyable`.

## 5. Not written yet, and why

| Part | Reason |
| --- | --- |
| classes `URL`, `URLSearchParams`, `TextDecoder` | they have several constructors ([lld/url.md](lld/url.md), [lld/text.md](lld/text.md)). The language allows that by a decision of its owner; the compiler does not have it yet. What is behind them is written and tested. |
| the further functions of local time of `Date` | `date.ts` of `globals-js` does not declare them yet. The two of [lld/date.md](lld/date.md) are written. |
| `console.count`, `console.time`, `console.group`, timers, events | their declarations are not in `globals-js` yet |
| `Math` constants and the further functions of `Math` | the same |
| `structuredClone` | `globals-js` writes it in the language; it is copied when it exists |
| `crypto`, `AbortController`, `fetch`, streams, `WebSocket` | the documents of the form are being corrected |
| `Intl` | Mojo has no ICU; a proposal comes first |

## 6. Tests

The compiler cannot yet build a program that uses a library with Mojo. So:

- `test/form.mjs` compares the copied files with their commit.
- `test/native.mjs` builds the programs of `test/native`, which call the native files, and runs them. Where `contract/cases` of `globals-js` covers a native file, they print the same output.
- The modules in the language do not depend on the platform. `test/language.mjs` builds them with `tsonic-js` and compares their results with those of Node for the same inputs.

Each build runs under a memory limit.
