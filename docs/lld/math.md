# Math

`src/math.ts` is copied. `src/math.mojo` has one function for each declaration.

| Functions | Mojo |
| --- | --- |
| `sqrt`, `floor`, `ceil`, `trunc` | `std.math`: exact, one instruction |
| `abs` | builtin `abs`, clears the sign |
| `round` | from `floor`: halves go up, and a result of zero for a negative input is -0, as the cases fix |
| `sign` | gives 1, -1, or the input itself for 0, -0 and NaN |
| `min`, `max` | One traversal of the lent slice. Any NaN gives NaN. Negative zero sorts below positive zero. Empty input gives positive infinity for min and negative infinity for max. |
| `hypot` | Accumulate the lent slice with scaled magnitude to avoid overflow. Empty input gives positive zero. Infinity wins even over NaN. |
| `clz32`, `imul`, `fround` | Count leading zeros including 32 for zero, multiply modulo 2^32 as unsigned then interpret the signed result, or round through Float32. |
| `random` | Take a platform pseudorandom fraction in [0, 1). |
| `cbrt`, `acosh`, `asinh`, `atanh`, `expm1`, `log1p`, `pow`, `exp`, `log`, `log2`, `log10`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh` | the C library, through `external_call` |

**Why not `std.math` for the last row.** In Mojo 1.3.0, `std.math.exp(709.7)` is infinite and `exp(-745.0)` is 0, where the results are 1.65e308 and 5e-324; `pow(NaN, 0.5)` is infinite; `log10`, `cbrt`, `hypot` and `tanh` differ from the C library in the last digit for common inputs. The C library is in every Mojo program.

JavaScript determines the special cases of `pow`. A NaN exponent gives NaN.
An infinite exponent on a base of magnitude one gives NaN. An exponent
of zero gives 1 even for a NaN base. Use the C operation for the remaining
inputs. The result category and sign are part of the contract.

Math and Number constants and predicates live in the copied Tsonic file.
`math.rules.json` describes the native operations. Arithmetic, conversions
and libm queries use only immediate values or the supplied read-only
slice. They report domain and range by IEEE results, without a Tsonic
failure. They need no mutable shared data and are valid on any thread.
The platform random source must support concurrent calls and return
directly without a fallible initialization. No function keeps a loan,
invokes the program or allocates an argument array for a slice.

The results are those of the C library of the system, which may differ from the exact value in the last digit: glibc 2.43 gives 3.0000000000000004 for `cbrt(27.0)`.
