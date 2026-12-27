# @tsonic/globals-mojo

Use Node 26.13.1 or later in the 26 series on Linux x64 with glibc 2.38 or later, or macOS 13.5 or later on Apple silicon. Keep optional dependencies enabled so npm can select the native compiler. [Set up the project](https://github.com/tsoniclang/tsonic/blob/main/docs/handbook/start/install.md).

`npm install @tsonic/globals-mojo`

This package supplies `js:globals` and `js:intl` for Tsonic on Mojo.
It implements the same 1,118 signatures and members as the
[JavaScript library](https://github.com/tsoniclang/globals-js).
See [scope](https://github.com/tsoniclang/globals-mojo/blob/main/docs/state.md) and [platform differences](https://github.com/tsoniclang/globals-mojo/blob/main/docs/differences.md).

Keep the `js:globals` import when switching targets. Install the
[matching package for JavaScript, Mojo, C# or Rust](https://github.com/tsoniclang/tsonic/blob/main/docs/handbook/modules/packages.md#match-the-import-to-the-package)
for Tsonic 0.3.0.

## Install and run a program

On Apple silicon use native arm64 Pixi, install the Xcode Command Line Tools and set `platforms = ["osx-arm64"]` in place of the Linux line below. Build with Mojo 1.3.0. Native programs can run from macOS 11 if their linked libraries support it.

On Linux x64 with glibc 2.38 or later, create
`pixi.toml` for the native packages.

```toml
[workspace]
name = "app"
channels = ["https://conda.modular.com/max", "conda-forge"]
platforms = [{ subdir = "linux-64", glibc = "2.38" }]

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
On Apple silicon, if the linker warns that an object was built for a newer macOS version, add `--target-triple "arm64-apple-macosx$(xcrun --sdk macosx --show-sdk-version)"` immediately after `mojo build` to target the installed SDK.

```sh
pixi run npx tsonic check
pixi run npx tsonic build
pixi run mojo build -I out/mojo out/mojo/start.mojo -o app
./app
```

The program prints `Distance = 5`.
