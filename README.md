# globals-mojo

The `js:` modules for Tsonic programs on Linux x64 with Mojo 1.3.0.
The library is in development. See [implemented operations](docs/state.md)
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
[design](docs/design.md) for the scope and exact interim inventories.
