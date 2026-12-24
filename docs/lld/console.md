# console

`src/console.ts` is copied. `src/console.mojo` has its two functions.

| Function | Mojo |
| --- | --- |
| `nativeLog(text: string)` | `print(text)` |
| `nativeError(text: string)` | `print(text, file=stderr)` |

- `print` of Mojo writes the text and a line feed with one `write` to the file descriptor, without a buffer of its own. So output to both streams keeps its order.
- The input is read during the call only.
- A write that the system refuses is not reported. A closed pipe ends the program by the signal, as usual on Linux.
- Thread `any`: each call is one `write` and uses no shared memory. Lines that are longer than `PIPE_BUF` from two threads can mix in a pipe.
- `count`, `time` and `group` are not written ([HLD](../HLD.md#5-not-written-yet-and-why)).
