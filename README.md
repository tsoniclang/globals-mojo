# globals-mojo

This package supplies `js:globals` and `js:intl` for Tsonic on Mojo.
It implements the same 1,118 signatures and members as the
[JavaScript library](https://github.com/tsoniclang/globals-js).
See [scope](docs/state.md) and [platform differences](docs/differences.md).

## Install and run a program

Create `pixi.toml` in an empty directory. Replace `file:///path/to/channel`
with the absolute URL of a channel containing the packages. This example
uses Linux x64 with glibc 2.38 or later.

```toml
[workspace]
name = "app"
channels = ["file:///path/to/channel", "https://conda.modular.com/max", "conda-forge"]
platforms = [{ subdir = "linux-64", glibc = "2.38" }]

[dependencies]
tsonic-mojo = "*"
mojo = "==1.3.0"
globals-mojo = "*"

[tasks]
build = "tsonic-mojo build && mojo build -I out/mojo out/mojo/start.mojo -o app"
```

```sh
pixi install
pixi run tsonic-mojo new
```

Replace `src/main.ts` with this program.

```ts
import { Math, console } from "js:globals";

export function main(): void {
    console.log(`Distance = ${Math.hypot(3.0, 4.0)}`);
}
```

Build the program and run it.

```sh
pixi run tsonic-mojo check
pixi run build
./app
```

The program prints `Distance = 5`.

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
