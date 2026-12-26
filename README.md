# globals-mojo

This package supplies `js:globals` and `js:intl` for Tsonic on Mojo.
It implements the same 1,118 signatures and members as the
[JavaScript library](https://github.com/tsoniclang/globals-js).
See [scope](docs/state.md) and [platform differences](docs/differences.md).

## Install and run a program

In an empty folder on Linux x64 with glibc 2.38 or later, or on macOS
on Apple silicon, create
`pixi.toml` for the native packages.

```toml
[workspace]
name = "app"
channels = ["https://conda.modular.com/max", "conda-forge"]
platforms = [{ subdir = "linux-64", glibc = "2.38" }, "osx-arm64"]

[dependencies]
mojo = "==1.3.0"
icu = ">=74,<100"
openssl = ">=3.5,<4"
libzlib = ">=1.3,<2"
libbrotlidec = ">=1.2,<2"
```

Install the compiler and library with npm.

```sh
pixi install
npm init -y
npm install --save-dev tsonic @tsonic/mojo
npm install @tsonic/globals-mojo
npx tsonic new mojo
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
pixi run npx tsonic check
pixi run npx tsonic build
pixi run mojo build -I out/mojo out/mojo/start.mojo -o app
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
