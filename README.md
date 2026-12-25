# globals-mojo

This package supplies `js:globals` and `js:intl` for Tsonic on Linux x64
with Mojo 1.3.0. With `globals-mojo` installed in the project's Mojo
environment, put this program in `src/main.ts`.

```ts
import { Math, console } from "js:globals";

export function main(): void {
    console.log(`Distance = ${Math.hypot(3.0, 4.0)}`);
}
```

The program prints `Distance = 5`. See the [implemented operations](docs/state.md)
and [differences between targets](docs/differences.md).

## Tests

Keep the checkout of `globals-js` at the revision in `form.json`.
The default checkout is a sibling. Set `FORM_SOURCE` to use another
path. Set `TSONIC_MOJO` to the Mojo executable, `TSONIC_DRIVER` to
`test/support/client.mjs` in a built `tsonic-mojo`, and `TSONIC_JS` to
`dist/start.mjs` in a built `tsonic-js`. The use check takes
`TSONIC_USES` from `test/support/uses.mjs` in that JavaScript target
and `TSONIC_ROOT` from the common compiler checkout.

Run `npm test` for the source comparison, native programs, installed
Mojo clients, portable checks and the shared suite. See the
[design](docs/design.md) for the scope and checks on both targets.
