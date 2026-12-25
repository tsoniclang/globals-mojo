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
result and keep no input. The installed Latin-1 case and portable probes
cover padding, whitespace, the high byte range and invalid inputs.
