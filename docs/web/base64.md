# Base64

`src/base64.ts` implements `btoa` and `atob` in Tsonic. An input
character to `btoa` is one byte. Reject values above U+00FF. Each
three-byte block yields four digits. Pad the last block with one or
two equals signs if needed.

For `atob`, remove only ASCII tab, line feed, form feed, carriage return
and space. If the resulting length is divisible by four, remove at most
two trailing equals signs. Reject a remainder of one or a character
outside the Base64 alphabet with `ERR_INVALID_CHARACTER`. Read six bits
per digit and write each complete byte as one character through the
UTF-8 helper. Ignore a final partial byte. Both operations own their
result and keep no input. The installed Latin-1 case and comparison client
cover padding, whitespace, the high byte range and invalid inputs.

## Byte operations

`src/text/base64.mojo` owns conversion between bytes and Base64 digits.
The public operations in Tsonic convert between bytes and Latin-1 text.
The private declarations are in `src/text/base64.ts`. The Node provider
takes this same native source through its form.

- `encode64` appends complete triples. It leaves a partial triple in the
  input until the caller marks the end. At the end it pads standard
  Base64 and omits padding for the URL alphabet.
- The web decoder implements the forgiving rules above. The JWK entry
  accepts only unpadded Base64url. It rejects whitespace, the standard
  alphabet's two extra symbols and any nonzero unused low bits.
- `decode_buffer` accepts both alphabets, ignores other characters, stops
  at the first equals sign and ignores any incomplete final byte.

The installed conversion client compares all URI and Base64 examples
with Node. The native program checks the URL alphabet and trailing bits,
the Buffer rules and the consumed length of incremental encoding.

### Files of base64

- `src/base64.ts`
