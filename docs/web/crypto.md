# Crypto

The [common crypto contract](https://github.com/tsoniclang/globals-js/blob/main/docs/web/crypto.md)
defines the algorithms, signatures, failures and field order. The Pixi
environment supplies OpenSSL 3 on both hosts. The [shared system loader](../design.md#openssl-loader) opens
libcrypto only when needed. No crypto operation requires libssl.

## Shared provider operations

The Node and web libraries use the same loader. They also share
the following private operations in `src/crypto`.

- `material.mojo` owns secret bytes and EVP key pointers. The handle
  in `handles.mojo` keeps a key alive through each operation.
- `pkey.mojo` creates keys through OpenSSL and imports or exports
  their public and private representations. The caller selects the
  accepted families, key sizes and curves.
- `functions.mojo` computes one digest, signs or verifies on an initialized
  key context and advances or finishes a cipher context. Each library owns its context and framing rules.
- `derivation.mojo` implements PBKDF2, HKDF and key agreement with
  the provider. Each call borrows input only until it returns and
  raises the provider failure to the caller.

Web key usages, length checks, bit masking and the rule for releasing
authenticated plaintext stay with the web API. Neither caller loads
the library or creates contexts when imported.

## Ownership

The entry in `crypto.ts` implements the public classes in Tsonic.
`crypto/model.ts`, `crypto/validation.ts`, `crypto/operations.ts`,
`crypto/handles.ts` and its rules come from the form. They define the
records, opaque handles, algorithm checks and parameter normalization.
The public wrapper checks usage, key type, algorithm compatibility and
extractability before any export, including wrap. Construct the JWK
directly from its named fields. No JSON encoding or parser is involved.
Use native declarations only for values that the target can name.

The native key holds an immutable reference to key material and the
metadata fixed at creation. A public key has only the public components.
Private and secret keys never expose their storage. Return fresh copies
of metadata, user-visible exports and other mutable results. Free
OpenSSL objects with their matching operation. Before releasing any
native secret byte buffer, clear it with OPENSSL_cleanse. Hold each
owner through the last native call, including in destructors.

## Execution

Synchronous random generation uses RAND_bytes. UUIDs use the same
source and the version and variant bits of version 4. Every subtle
operation returns a task. Validate its inputs within that task. Send
work that may block to the runtime pool, including digest, AES, key
generation, key agreement, derivation, import, export and signing.
The worker owns its parameters and bytes. Hold immutable key references
until completion. No borrowed bytes, callbacks, loop state or native
error queue cross a thread boundary.

Use the established EVP interfaces for cryptographic operations.
OpenSSL authenticates AEAD ciphertext. Never release decrypted output
until authentication succeeds. Use CRYPTO_memcmp when comparing tags
or MACs. Return one failure for decryption errors. Never return a
padding, content or authentication reason. For every operation clear
the error queue before invoking OpenSSL, then consume failures on that
same thread.

## Checks

Run all common crypto clients. Test known answers for digest, MAC, key
derivation and encryption. Check imports, exports, encryption, signatures
and key agreement against Node in each direction. Include rejected
usages, non-extractable keys, incompatible keys and malformed encodings.

### Files of crypto

- `src/crypto.ts`
- `src/crypto/__init__.mojo`
- `src/crypto/bytes.mojo`
- `src/crypto/bytes.rules.json`
- `src/crypto/bytes.ts`
- `src/crypto/cipher.mojo`
- `src/crypto/cipher.rules.json`
- `src/crypto/cipher.ts`
- `src/crypto/derivation.mojo`
- `src/crypto/derive.mojo`
- `src/crypto/derive.rules.json`
- `src/crypto/derive.ts`
- `src/crypto/fields.mojo`
- `src/crypto/fields.rules.json`
- `src/crypto/fields.ts`
- `src/crypto/functions.mojo`
- `src/crypto/handles.mojo`
- `src/crypto/handles.rules.json`
- `src/crypto/handles.ts`
- `src/crypto/jwk.ts`
- `src/crypto/keys.mojo`
- `src/crypto/keys.rules.json`
- `src/crypto/keys.ts`
- `src/crypto/material.mojo`
- `src/crypto/model.ts`
- `src/crypto/oaep.mojo`
- `src/crypto/operations.ts`
- `src/crypto/pkey.mojo`
- `src/crypto/signature.mojo`
- `src/crypto/signature.rules.json`
- `src/crypto/signature.ts`
- `src/crypto/usages.ts`
- `src/crypto/validation.ts`
