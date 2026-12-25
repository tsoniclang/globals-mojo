# console

The public class in `src/console.ts` is copied from globals-js. It joins
text parts with a space. `src/console.mojo` implements its declarations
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
decreases a positive depth and cannot fail. The monotonic clock takes a
valid Linux clock id and writes to a local timespec.

`src/pipe.mojo` owns the Linux write guard in this package. node-mojo takes
its exact source. A regular file cannot raise SIGPIPE and bypasses the guard.
Write UTF-8 directly from the text. Do not close the process descriptors.
A closed reader gives `EPIPE`. A pipe write temporarily blocks SIGPIPE
on the writing thread, preserves any pending signal, consumes a fresh
signal on EPIPE and restores the saved mask on every exit. Process-wide
signal dispositions stay unchanged. Check both channels, groups, timers,
empty input, assertions and a closed reader.
