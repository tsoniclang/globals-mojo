# Math

`src/math.ts` supplies the public types, constants and numeric predicates.
The functions in `src/math.mojo` use the operations of Mojo 1.3.0.
The shared `Math.round` rule applies only to the library. The other
operations keep the native results, including NaN, infinities and signed zero.
No call keeps a loan, invokes a callback or changes a user object.
The signatures and thread rules are in `src/math.rules.json`.

| Query | Operation |
| --- | --- |
| `round` | Take the floor. If the distance from the floor is at least one half, return the ceiling. This keeps negative zero for −0.5 and preserves large integers. |
| Elementary functions, powers and transcendental functions | The corresponding scalar operation in Mojo |
| `min`, `max` | Reduce in input order from the first value. The empty slice gives the appropriate infinite identity. |
| `hypot` | Reduce by the native two-argument operation starting at zero. |
| `sign` | Compare with zero. Copy the sign onto 1 for either nonzero sign, leave zero and unordered values unchanged. |
| `clz32`, `imul`, `fround` | Native leading-zero count, signed 32-bit product, conversion through Float32 |
| `random` | Uniform bits from the system generator `arc4random_buf`. Scale a binary64 significand to the half-open interval [0, 1). |

The native cases compare the exact bits of result pairs for ties,
zeros, extrema and powers. NaN comparisons check the classification.
Shared tests cover values whose public results agree on both targets.

### Files of math

- `src/math.mojo`
- `src/math.rules.json`
- `src/math.ts`
