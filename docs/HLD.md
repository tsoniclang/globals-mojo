# High-level design

`globals-mojo` supplies the installed `js:` library on Linux. The
[globals-js scope](https://github.com/tsoniclang/globals-js/blob/main/docs/scope.md)
and its linked pages define the public form, including `js:globals` and the
separate `js:intl` module.

## 1. Rules

- Use the same signatures, ownership, failure points and JavaScript results.
  Intentional differences are common to all implementations and have a
  reason in the globals-js design. Only operations impossible on this
  platform may be omitted from the completed library. Record each in scope
  with the reason. An import gets the ordinary missing-export diagnostic.
- Tsonic owns the portable algorithms. Mojo supplies host services through
  its standard library or system libraries. The last digits of inexact math
  functions may differ. Special values and signed zero follow JavaScript.
- Importing a module starts no work. A native state is a `Defaultable`
  struct of the same module. The target supplies a mutable reference after
  an optional loop and before the declared arguments. It creates each state
  on first use per thread and releases it with the loop.
- The [target's native file rules](https://github.com/tsoniclang/tsonic-mojo/blob/main/docs/design/lld/06-libraries.md#8-native-files)
  require a Mojo package at the source root with an initializer in each
  native subpackage. The build links the directory in place under
  `tsonic_native/<package>`. Imports are relative. Each declaration has its
  implementation and rules at the matching module path.

### Linux only

The following dependencies belong to the native files under `src/`.
They describe the Linux build. A macOS implementation needs its own
system bindings and the same public results.

| File | Linux only |
| --- | --- |
| `pipe.mojo` | `pwritev2` and `RWF_NOSIGNAL`, glibc `__errno_location`, Linux errno and signal numbers, signal set layout, mask operations and `sigtimedwait` fallback |
| `console.mojo` | glibc `strerrorname_np` and backtrace binding, Linux monotonic clock number |
| `performance.mojo` | `/proc/self/stat` process start field, `CLOCK_BOOTTIME`, Linux clock and `sysconf` numbers |
| `date.mojo` | glibc `struct tm` layout, 64-bit `time_t` and Linux real-time clock number |
| `icu.mojo` | versioned `libicuuc.so` names and `RTLD_NODELETE` |

## 2. Files that are copied from globals-js

The files that are purely in the language, or that have only the form and `declare function`, are exact copies. `form.json` names the commit of `globals-js` and the paths. `scripts/take-form.mjs` takes them from that commit, and `test/form.mjs` compares every byte. A copied file is not edited here: the change is made in `globals-js` and taken again.

The script and the test find the repository in the folder that `FORM_SOURCE` names; without it, in `../globals-js`.

The shared Date files are `date/calendar.ts`, `date/iso.ts` and
`date/local.ts`. The public Date class has the corresponding non-locale
methods while its locale methods depend on the separate `js:intl` group.

This package owns the [URL parser and domain conversion](lld/url.md).
The private source set is `src/url/{authority,host,ipv4,ipv6,list,parser,path,percent,query,record,setters}.ts`,
`src/text/{hex,utf8,utf16}.ts`, `src/url/__init__.mojo`,
`src/icu.mojo`, `src/url/host.mojo` and `src/url/host.rules.json`. The node-mojo form pins
these files here and compares every byte. Correct them here only.
This package also owns `src/pipe.mojo`, the Linux write guard shared by
both packages. The node-mojo form pins and checks it with the URL files.
The packages have independent public classes and no runtime dependency
on each other.

The public entry points expose the implemented groups. Every helper,
including the calendar and ISO modules, belongs in `tsonic.json` under
`internal`. The implementation status identifies any gaps.

## 3. Directory structure

The tree includes the phase A native package layout.

    tsonic.json                name, targets, internal modules
    package.json               @tsonic/globals-mojo
    form.json                  the commit of globals-js and the copied files
    docs/
      HLD.md                   this file
      state.md                 where the work stands
      lld/                     console, math, date, uri, core, text, url, performance
    scripts/
      take-form.mjs            copies the files of form.json
    src/
      __init__.mojo            package root
      globals.ts               exports the available global names
      console.ts               copied
      console.mojo             output
      pipe.mojo                shared write guard
      console.rules.json
      math.ts                  copied
      math.mojo                the functions of Math
      math.rules.json
      date.ts                  Date, constructors and getters
      date/calendar.ts         copied
      date/iso.ts              copied
      date/local.ts            copied
      date.mojo                clock and host time conversions
      date.rules.json
      uri.ts                   copied
      core.ts                  encodeURI, decodeURI, escape, unescape, atob, btoa, parseFloat, parseInt, isNaN, isFinite
      text.ts                  TextEncoder, the options and results of text coding
      text/label.ts            the labels of encodings, for TextDecoder
      text/utf8.ts             decoding UTF-8 with replacement characters
      text/utf16.ts            decoding UTF-16, and UTF-16 units of a character
      text/singlebyte.ts       decoding windows-1252
      text/hex.ts              hexadecimal digits and percent escapes
      icu.mojo                 loader for the system or conda ICU library
      url.ts                   URL and URLSearchParams
      url/record.ts            the parts of a URL and their text
      url/parser.ts            scheme, relative URLs and files
      url/authority.ts         input, scheme, user, host and port
      url/path.ts              path, query and fragment
      url/setters.ts           the changes of a URL
      url/host.ts              hosts
      url/ipv4.ts              IPv4 addresses
      url/ipv6.ts              IPv6 addresses
      url/percent.ts           percent encoding sets
      url/query.ts             application/x-www-form-urlencoded
      url/list.ts              changes of a list of query entries
      url/__init__.mojo        native URL package
      url/host.mojo            domain conversion
      url/host.rules.json
      performance.ts           performance and its entries
      performance.mojo         the clock and the timeline
      performance.rules.json
    test/
      pending.json             unfinished installed clients and dependencies
      form.mjs                 copied files against their commit
      native.mjs               builds the programs of test/native and runs them
      native/test_*.mojo       call the native files
      language.mjs             builds the modules in the language with tsonic-js and compares with Node
      language/groups.mjs      the programs and what Node gives
      language/urls.mjs        loads the URL inputs owned by globals-js

## 4. Coverage

[State](state.md) records implementation gaps and the limits of the probes.
Each phase includes the public entry points for the group.

| Phase | Modules |
| --- | --- |
| A | Complete the partial console, Math, Number and Date surfaces. The URL parser and setters need the public URL and URLSearchParams classes. The existing URI and core functions need verification through the native backend. |
| B | Complete the text and performance subsets including TextDecoder and observers. Add clone, timers, events, abort, crypto, streams, fetch and websocket. |
| After the common clients and site generator | Add the separate intl module and the locale-dependent formatting operations that require it. |

The contract includes mutable receivers for value changes, a mutable loan
from `URL.searchParams` to the parameters owned by its URL and a Copyable
bound for structuredClone. Public snapshots have readonly fields.

## 5. Tests

`test/form.mjs` checks the copied source and `test/native.mjs` builds the
native probes against the package layout. `test/language.mjs` compares
the portable algorithms with Node. These checks complement the installed
clients. Only a linked client tests the Mojo declarations and target rules.

The [reference runner](https://github.com/tsoniclang/globals-js/blob/main/docs/design.md#6-tests)
owns all cases, including generated URLs, fixtures and expected results.
Use `TSONIC_PROVIDER` for this package and `TSONIC_DRIVER` for
`tsonic-mojo/test/support/client.mjs`. The command builds each client with
the installed package. `test/pending.json` names each unfinished client
and the module it needs. Every listed client runs. Unknown or duplicate
paths, a listed pass and an unlisted failure all fail the run. A pending
client counts separately until its group is complete.

Check public signatures against the reference inventory in both directions,
including overloads, access, field order, abilities, ownership and origins.
The module pages justify the thread and failure rules of each native
operation. The linked probes check actual host calls, error delivery and
lifetime. Phase C requires all common clients. Limit memory, swap, time,
tasks and output on each build and run.
