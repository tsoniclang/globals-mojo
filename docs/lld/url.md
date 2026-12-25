# URL and URLSearchParams

The parser of the URL Standard is written in the language in `url/`. Domain conversion is native.

## Parsing

`parseUrl(text, base)` gives a `UrlRecord` or null. `url/authority` removes tabs, line ends and the outer spaces, and reads the scheme and the authority; `url/parser` has the states for relative URLs and files; `url/path` the path, the query and the fragment; `url/host`, `ipv4` and `ipv6` the hosts. The query of a record is always UTF-8.

`url/setters` has the changes that the setters of the standard make. `url/record` gives the text of a record and its origin.

`url/query` reads and writes `application/x-www-form-urlencoded`. `url/list` removes, sets and sorts entries; the order of names is that of their UTF-16 units.

## Domains

`url/host` lowercases every all-ASCII domain, including labels beginning with `xn--`. Every other domain goes to `nativeDomainToAscii(domain): string | null`, which is `idn2_to_ascii_8z` of libidn2 with NFC and UTS 46 without transitional mappings. The library is loaded at the first such name and stays loaded. Without `libidn2.so.0` the call raises.

The declaration, native function and rules belong to `url/host`.
Domain conversion can run on any thread. The loader and conversion
operations are thread-safe and the result buffer belongs to the call.
Reject embedded NUL before passing text to C. Release each allocated
result once. Invalid labels produce null, and a library load failure
raises. No callback or loan survives the call.

The [shared files](../HLD.md#2-files-that-are-copied-from-globals-js)
are owned here. The node-mojo wrapper also uses the Unicode direction
of domain conversion, with the same buffer and thread rules.

Node decides the result even where libidn2 disagrees. For example, Node 26 accepts
`https://xn--a/`. The common URL cases check host conversion against Node.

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
