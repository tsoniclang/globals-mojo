# URL and URLSearchParams

In `js:`, `URL` and `URLSearchParams` have one owner and `searchParams()` lends the live parameters, while the corresponding `node:url` handles are `Copyable`.

The parser of the URL Standard is written in the language in `url/`. Domain conversion is native.

## Parsing

`parseUrl(text, base)` gives a `UrlRecord` or null. `url/authority` removes tabs, line ends and the outer spaces, and reads the scheme and the authority; `url/parser` has the states for relative URLs and files; `url/path` the path, the query and the fragment; `url/host`, `ipv4` and `ipv6` the hosts. The query of a record is always UTF-8.

Keep one scalar list for the cleaned input. Remove tabs and line endings
while building it. When trimming, omit leading controls and spaces and
discard only the trailing run of them. Write scheme letters in lower
case while collecting the bytes. Check plain ASCII domain bytes and
lower them as they are collected. A percent escape or non-ASCII
character takes the whole name through decoding and the usual domain
rules. Opaque hosts keep their own character set. Inspect only the last
nontrailing label when deciding whether to run the IPv4 parser.

Read the last label directly from the domain bytes before testing for
IPv4. The authority scan records the last user information separator and
whether a colon requires inspecting brackets.

Recognize literal and percent-encoded dot segments before encoding.
Keep path segments in a single encoded byte list, each preceded by a
slash. Repeated slashes and an empty final segment keep their separators.
An escaped slash stays data. Shortening removes the last segment and
its separator, except for a file drive at the root.

`url/setters` has the changes that the setters of the standard make. `url/record` gives the text of a record and its origin.
`serialize` renders its segments once and passes that path to `serializePath`.
The Node library supplies a path it already holds as text. For a hierarchical
URL without a host, write `/.` ahead of a path starting with `//` to keep
that path distinct from an authority. Opaque paths need no such prefix.
Both calls preserve an empty query or fragment exactly.

`url/query` reads and writes `application/x-www-form-urlencoded`. `url/list` removes, sets and sorts entries; compare names in UTF-8 order by scalar value, retaining the original order of equal names.

## Domains

The conversion in `url/host.ts` follows Node's URL result. Lowercase an
all-ASCII name without asking ICU. This includes `xn--` labels. Node 26
keeps `xn--a.com` in this path even though decoding that label is invalid.
A non-ASCII name, including every label of `xn--a.ß.de`, goes to ICU as a
whole. That mixed example is invalid. In either case the parser then
checks forbidden characters and whether to parse an IPv4 address.
A name containing NUL cannot cross into the conversion library.

`intl/icu.mojo` opens the common ICU library (`icu` from conda-forge or the
system library) on first use. Reuse the [common library of the thread](intl.md#boundaries).
The loader alone selects and checks its major version. Keep the library loaded. A missing ICU library is an explicit
failure of a conversion that needs it. No work occurs on import. ICU 74
and 78 can differ for newly assigned characters and changed mappings in
their Unicode data. Use stable names from both versions in comparisons.

`url/host.mojo` owns the [ICU UTS 46 service](https://github.com/unicode-org/icu/blob/release-78.1/icu4c/source/common/unicode/uidna.h).
A `Defaultable` state on the calling thread holds the opened service,
initially empty. Close it on release. Use nontransitional conversion in
both directions, with the Bidi and ContextJ checks. Ignore only the
empty-label, label and domain length and three hyphen errors. All other
label errors make `nativeDomainToAscii` return null. The Unicode direction
of node-mojo needs `nativeDomainToUnicode` only for an ASCII host with an
`xn--` label. If that conversion fails validation, keep the original ASCII
form. Use explicit byte lengths and retry only on buffer overflow.

The declarations and rules belong to `url/host`. Both conversions can
run on any thread. The loader and ICU service are thread-safe, the
state belongs to one thread, and the output buffer belongs to one call.
Opening a library or service can fail. A system error from ICU raises,
separately from invalid domain input. No callback or loan survives the
call. Both providers take the [same files](../design.md#4-shared-platform-operations).

Compare with Node for emoji, sharp s, final sigma, valid and invalid
Punycode, hyphens, a long label, right-to-left text with mixed digits,
and a joiner in Latin text. Exercise the reverse conversion too.

## Classes

`src/url.ts` defines the public classes and re-exports the entry value
of `url/query`. `URL.canParse` and `URL.parse` return false and null for
invalid input. Constructors and `setHref` report `ERR_INVALID_URL`.
Parse before replacing a live record. An invalid ordinary setter leaves
the affected field alone as specified by the URL standard.

The externally callable constructor forms are those of globals-js. The
private input `NativeURLSearchParams` also gives the parameter constructor
the unmodified query and a `Shared<Atomic<boolean>>` change flag. A URL
and its parameter list each own a reference to that flag. Reading a view
alone preserves the record's query, including its exact escaping. A change
sets the flag. Standalone lists need no flag. The flag carries just this
one bit across the two private class boundaries.

```ts
export class URLSearchParams {
    constructor();
    constructor(init: string);                            // a leading "?" is left out
    constructor(init: Slice<URLSearchParamsEntry>);
    // and the methods of the form
}

export class URL {
    constructor(input: string);                           // ERR_INVALID_URL if it is none
    constructor(input: string, base: string);
    // and the methods of the form
}
```

A `URL` owns its record and its `URLSearchParams`. `searchParams(this: mut<URL>): mut<URLSearchParams, this>` returns a loan of it. The parameters keep whether they were changed: the query of the URL is their text if so, and otherwise that of the record. `setSearch` and `setHref` write the record and make the parameters anew.

## Network endpoint

The private `url/endpoint.ts` gives HTTP and WebSocket callers the
hostname without IPv6 brackets, the effective port, the request path
with its query and the security flag. Use port 443 by default for HTTPS
and WSS, 80 for HTTP and WS. The callers validate the scheme first.

### Files of url

- `src/url.ts`
- `src/url/__init__.mojo`
- `src/url/authority.ts`
- `src/url/endpoint.ts`
- `src/url/host.mojo`
- `src/url/host.rules.json`
- `src/url/host.ts`
- `src/url/ipv4.ts`
- `src/url/ipv6.ts`
- `src/url/list.ts`
- `src/url/parser.ts`
- `src/url/path.ts`
- `src/url/percent.ts`
- `src/url/query.ts`
- `src/url/record.ts`
- `src/url/setters.ts`
