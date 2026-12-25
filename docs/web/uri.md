# URI functions

The shared file `src/uri/component.ts` owns component encoding and
decoding. `src/uri.ts` re-exports those functions and supplies the four
whole-URI and legacy operations. The installed URI clients exercise both
the module and aggregate paths.

`encodeURI` preserves reserved characters and emits uppercase percent
escapes for the remaining UTF-8 bytes. `decodeURI` preserves the original
three characters of an escape for a reserved character, including its
hexadecimal case. Malformed escapes or invalid UTF-8 raise an error.
`escape` and `unescape` work on UTF-16 units. Unrecognized escapes remain
literal. Combine each valid surrogate pair and reject an isolated surrogate
because a Tsonic string contains Unicode scalar values.

### Files of uri

- `src/uri.ts`
- `src/uri/component.ts`
