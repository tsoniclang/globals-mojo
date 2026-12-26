# Internationalization

The [common Intl design](https://github.com/tsoniclang/globals-js/blob/main/docs/web/intl.md)
owns the signatures, option values, defaults and failures of `js:intl`.
Use the separate `intl.ts` entry. The globals entry does not re-export it.

## Boundaries

Each private module in `intl/` has one service. Its Tsonic source owns
the constructors, options and resolved records, copies the caller's
inputs and checks the allowed values. Use the pinned `options.ts` for
a single locale or an empty list. The target constructs every program
record in Tsonic. Pass scalars, slices and declared native types at the
native boundary. A formatter owns its resolved options and any ICU
objects it keeps. Its native handle has identity. Program code cannot
reach the pointers or construct a formatter from a handle.

`icu.mojo` opens `libicuuc` and, for internationalization, the matching
`libicui18n`. The suffix on every function name comes from the selected
major version. Probe 99 down to 74. URL processing uses only the common
library. Reuse its handle for Intl when matching data is present. If
the data is unavailable search lower versions for a complete pair. A
URL after Intl takes the common library from the selected pair. Check
the versioned symbols before caching a library. A misnamed library
reports its file and the missing symbol. Missing
libraries fail at first use with one diagnostic naming the required
libraries. One lazy thread state supplies the same native handle to each
service on that thread. Unsupported data never silently selects English. Keep the
owner alive through the final native call, close each object using its
paired ICU function and keep buffers through all calls borrowing them.

Use ICU status codes on the calling thread. Preflight variable output,
allocate for the length and terminator and repeat. A truncated result is
an error. Native text conversions accept explicit lengths where ICU
allows them. Reject embedded zeroes in tags and identifiers passed as C
strings. Use ICU’s UTF-16 boundaries for both the reported indices and slices
of the UTF-16 input. Convert the slices to Tsonic strings.
An offset inside a surrogate pair is never a segment boundary.

## Services

| Module | Owns |
| --- | --- |
| icu | Versioned library access, state, conversions and formatter lifetimes |
| tags | Parsing and matching language tags |
| values | Canonical locale lists, supported values and the IntlPart record |
| options | Empty and single locale lists |
| digits | Fraction or significant digit settings shared by numbers and plurals |
| patterns | ICU date patterns, calendar and time zone resolution |
| elapsed | Exact duration arithmetic, formatted components and joins |
| parts | Reconstruction of formatted text and typed snapshots of its parts |
| locale | BCP 47 parsing, canonicalization, extensions and likely subtags |
| collator | Comparison and collation attributes |
| segmenter | Break iteration, word status and the mapping to the original input |
| display | Labels for language, region, script, currency, calendar and date fields |
| lists | List patterns and the boundaries between literals and elements |
| numbers | Number skeletons, number and range output, rounding and parts |
| plurals | Cardinal and ordinal selection, including ranges |
| relative | Relative units, numeric choices and parts |
| dates | Calendar, zone, styles and patterns, ranges and the shared Date locale methods |
| durations | Duration fields, unit presentation, subsecond precision and joining |

Use ICU to obtain locale data, canonical tags, supported formats and
boundaries. Use the language's closed sets for values the contract
limits. A locale list keeps the first occurrence of each canonical tag.
Validate the entire list before selection. A selected formatter resolves
locale and options once. Return fresh records and arrays. A list of parts
in output order reconstructs the complete formatted text. Preserve the
unit and the source of each range part.

Use the integer form for integer number inputs. Preserve integral
duration components through decimal composition and ICU's integer or
decimal formatting functions. Date values stay in integer milliseconds
until the checked conversion to ICU's UDate. NumberFormat retains the
public float64 inputs. Date locale entry points delegate to the date
formatter with the respective date, time or combined defaults.

`nativeFormatNumber` and `nativeFormatRange` use the same ICU
formatters and range checks as the parts operations. They borrow the
entire formatted text while its result is alive and convert it once
to UTF-8. Only a request for parts enumerates and splits fields.
ICU can report errors during both formatting and conversion. The
program thread owns the formatter and no callback can run in either
operation. Each number formatter has one reusable result per operation
(single number or range). The same pair serves plural selection.
The program thread finishes reading the result before any reuse. No
returned text or part holds a view of the ICU allocation.
Check that a number and a range each give the same text as
the concatenated parts, including signs and localized currency.

Use unsigned magnitudes for duration fields so the smallest signed
64-bit value can be formatted without overflow. Carry the lower groups
of three digits in the same unsigned type. Accept all component ranges
with at least one field present and a consistent sign. Pass each number
to ICU with its sign intact. Classify a sign part by its actual text
when ICU supplies one for NaN.

## Differences

The sum of duration parts below one second is exact on Mojo and has the precision of the JavaScript engine (about 16 digits) on JavaScript.

## Checks

Run all common Intl and Date locale clients. Test native growth with an
output larger than an initial buffer. Check segments and parts after
non-BMP characters and combining sequences. For a direct comparison
with Node, print both ICU versions and compare locale text only if they
match. Retain the common checks on structure, order and established
examples with every version.

### Files of intl

- `src/intl.ts`
- `src/intl/__init__.mojo`
- `src/intl/collator.mojo`
- `src/intl/collator.rules.json`
- `src/intl/collator.ts`
- `src/intl/dates.mojo`
- `src/intl/dates.rules.json`
- `src/intl/dates.ts`
- `src/intl/digits.ts`
- `src/intl/display.mojo`
- `src/intl/display.rules.json`
- `src/intl/display.ts`
- `src/intl/durations.ts`
- `src/intl/elapsed.ts`
- `src/intl/icu.mojo`
- `src/intl/icu.rules.json`
- `src/intl/icu.ts`
- `src/intl/lists.mojo`
- `src/intl/lists.rules.json`
- `src/intl/lists.ts`
- `src/intl/locale.mojo`
- `src/intl/locale.rules.json`
- `src/intl/locale.ts`
- `src/intl/numbers.mojo`
- `src/intl/numbers.rules.json`
- `src/intl/numbers.ts`
- `src/intl/options.ts`
- `src/intl/parts.mojo`
- `src/intl/parts.rules.json`
- `src/intl/parts.ts`
- `src/intl/patterns.mojo`
- `src/intl/plurals.mojo`
- `src/intl/plurals.rules.json`
- `src/intl/plurals.ts`
- `src/intl/relative.mojo`
- `src/intl/relative.rules.json`
- `src/intl/relative.ts`
- `src/intl/segmenter.mojo`
- `src/intl/segmenter.rules.json`
- `src/intl/segmenter.ts`
- `src/intl/tags.mojo`
- `src/intl/tags.rules.json`
- `src/intl/tags.ts`
- `src/intl/values.mojo`
- `src/intl/values.rules.json`
- `src/intl/values.ts`
