# console

The public class in `src/console.ts` is copied from globals-js. It joins
text parts with a space. `src/console/__init__.mojo` implements its declarations
and `src/console.rules.json` describes their effects.

| Native operations, with prefix `native` | Effect |
| --- | --- |
| `Log`, `Info`, `Debug` | Write the text to standard output with a newline. Empty text gives one line feed. |
| `Error`, `Warn` | Use the error descriptor. |
| `Trace`, `TraceEmpty` | Write the trace line and the platform stack to the error descriptor. |
| `Assert`, `AssertText` | A true condition has no effect. A false condition writes the assertion line to the error descriptor. |
| `Count`, `CountLabel`, `CountReset`, `CountResetLabel` | Increment and print the count, or reset it. A missing counter on reset generates a warning. |
| `Time`, `TimeLabel`, `TimeLog`, `TimeLogLabel`, `TimeEnd`, `TimeEndLabel` | Save monotonic time, print elapsed time, or print and remove. A repeated start or missing timer generates a warning. |
| `Group`, `GroupEmpty`, `GroupCollapsed`, `GroupCollapsedEmpty`, `GroupEnd` | Write a supplied heading then add two spaces of indentation per level. Ending a group stops at zero. Indent each line. |
| `Dir` | Write the compact text representation. |

## State and rules

A `Defaultable` console state owns counter values, start times and group
depth. A missing label means `default`. Keep only the label keys required
by live entries. The backend creates the state on first use. All operations
use the program thread, as they share the console of that program.
No call invokes the program or keeps a loan. Each call that can write,
including warnings, can raise the system error. `nativeGroupEnd` only
decreases a positive depth. `nativeGroupEmpty` and
`nativeGroupCollapsedEmpty` only increase the depth. None of these
operations writes or has a failure channel. The monotonic clock takes a
valid host clock id and writes to a local timespec.

## Output

`src/system/write.mojo` owns write completion and chooses the native call
in `src/system/linux.mojo` or `src/system/macos.mojo`. Both packages use these files.
The same `system/write.mojo` defines `Poll` and the only call to `poll`.
Pass a mutable span of records containing the descriptor, requested
events and ready events. Use its length as the descriptor count. The
native count is unsigned and uses 64 bits on Linux x86-64 and 32 bits
on macOS arm64. The caller chooses the timeout and handles interruptions.
Read errno and report a system failure through `src/system/errno.mojo`.
On macOS set `F_SETNOSIGPIPE` on the open file description before
a cursor write. Keep the flag on for other writers on this description.
Report any failure before writing. Use `writev` without changing any
thread signal mask, pending signal or process disposition.

On Linux every non-socket cursor write uses `pwritev2` with offset −1 and `RWF_NOSIGNAL`
(0x100). Linux [6.18 defines the flag](https://github.com/torvalds/linux/blob/v6.18/include/uapi/linux/fs.h#L400-L406)
and [applies it to pipe writes](https://github.com/torvalds/linux/blob/v6.18/fs/pipe.c#L428-L432).
This preserves the descriptor cursor behavior of `write` and
suppresses SIGPIPE on a closed reader. Use the same operation for regular
files and pipes without checking descriptor kind. A socket uses
`MSG_NOSIGNAL` from `system/write.mojo`. Write directly from borrowed UTF-8 or byte spans.
`write_once` returns the transferred count or the negative saved errno.
The console and whole-file writer continue at the first unwritten byte
on a short result. A file handle can return that short count. Both
clients retry EINTR and keep the original descriptor open. Check a short
write to a nonblocking pipe and a positioned write rejected with ESPIPE.

On Linux EOPNOTSUPP writes nothing. Only on this result use a guarded write for
that attempt. Never cache support. Save the calling thread's signal mask,
block SIGPIPE and check if it was already pending. Save errno immediately
after writing. On EPIPE with no earlier pending signal, consume a fresh
SIGPIPE by `sigtimedwait` with zero timeout, retrying EINTR. A disposition
that ignores SIGPIPE need not leave a signal. Restore the original mask
on every exit and preserve any previously pending signal. Never change a
process signal disposition. If protection cannot be established, do
not write.

Test each path against a closed reader. Test the guard with SIGPIPE
already blocked and with it already pending. Check a successful write to
each destination and both console channels, groups, timers and assertions.

### Cost

A Linux x86-64 control writes one 23-byte line at a time. Medians in
nanoseconds per write over nine alternating batches of 50,000 lines
show the cost of applying the fallback on every call. A draining child
consumes the pipe. The file is a local regular file.

| Destination | write | masked write |
| --- | ---: | ---: |
| Pipe | 510 | 1,796 |
| File | 790 | 1,782 |

The installed Mojo client calls `console.log("hello from console.log")`
50,000 times in each of eleven runs on Linux 7.0.0 x86-64 with Mojo 1.3.0
and the production flags. Rotate the four binaries between batches. The
plain write control joins the line and newline. The other variants have
one vector for borrowed text and one for the newline. Zero flags and
RWF_NOSIGNAL differ only in the flag. The fallback forces `writev` under
the signal mask. Verify the exact 1,150,000 bytes each time. Medians in
nanoseconds per line include startup and pipe or regular file delivery.

| Destination | write | Flag zero | RWF_NOSIGNAL | Masked writev |
| --- | ---: | ---: | ---: | ---: |
| Pipe | 795 | 975 | 1,007 | 2,529 |
| File | 1,121 | 1,246 | 1,245 | 2,266 |

The flag adds 32 ns per pipe line in this run. The masked fallback
costs more than an ordinary write on both destinations.

### Files of console

- `src/console.rules.json`
- `src/console.ts`
- `src/console/__init__.mojo`
