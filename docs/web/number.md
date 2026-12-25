# Number parsing

The four numeric queries and both forms of integer parsing in
`src/number.ts` call native operations in `src/number.mojo`. These
operations depend on no mutable state, keep no loan, make no callback
and may run on any thread. Their rules are in `src/number.rules.json`.

Use Mojo's `atol` directly for signed 64-bit values, with the specified
radix when given. Use `atof` for double precision. Both consume a whole
value. A conversion error, including integer overflow, gives null.
Classification uses `isfinite` and `isnan`. The optional result
distinguishes NaN from an unsuccessful conversion. Do not convert
integers through floating point.

The installed cases check both subpath and aggregate imports. The
native program compares each result directly to the platform operation
over ordinary values, the signed endpoints, text containing suffixes,
signed zeros, large exponents, invalid and explicit radices.

### Files of number

- `src/number.mojo`
- `src/number.rules.json`
- `src/number.ts`
