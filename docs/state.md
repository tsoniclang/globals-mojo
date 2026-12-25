# Implementation status

[The public contract and phases](HLD.md#4-coverage) set the scope. No
operation has a confirmed platform exclusion.

## Available code and evidence

The copied files in `form.json` cover a subset of console, math, Date and
the URI helpers. The native probes exercise output, math, local time,
domain conversion and performance. The Tsonic harness exercises URI and
base64 operations, number parsing, text codecs and URL parsing with a
JavaScript target. The harness needs the console, math and date native
files from the `form.json` source commit. The current JavaScript console
rules include calls absent from this subset, so those rules fail with IN10
before a client runs. These checks do not verify the Mojo library links,
native rules or the public surface through `globals.ts`.

## Outstanding checks and implementation

- Phase A refreshes the copied files from the checked form. It makes
  date/calendar and date/iso private, adds package initializers and pairs
  the declaration in `url/host.ts` with `url/host.mojo` and its rules.
  The current native URL files sit at the root.
- The console implementation has only two output calls. The math bridge
  takes two inputs for min, max and hypot and delegates pow directly to C.
  The date bridge implements local conversions that the public module still
  lacks. Phase A closes these gaps and implements the public URL classes,
  including Node's treatment of domain labels.
- Phase B includes TextDecoder and the remaining web APIs. The performance
  timeline needs the Defaultable trait, chronological queries and the
  common clear overloads. The compiler supports static overloads and
  multiple constructors. Verify the public names directly.
- The linked Mojo clients, comparison of both scopes and shared test suite
  remain outstanding. The phase A harness must run clients using the
  installed native package. Phase C checks every group.
