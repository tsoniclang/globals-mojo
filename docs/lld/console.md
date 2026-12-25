# console

The Tsonic class in `src/console.ts` joins text parts with a space and
sends the resulting text to the corresponding native operation. Log writes
to stdout and error to stderr. Both append a newline. Native functions
run on the program thread and read their inputs only during the call.

An output failure is a platform error. A closed reader gives `EPIPE`.
A pipe write temporarily blocks SIGPIPE on the writing thread, preserves
any pending signal, consumes a fresh signal on EPIPE and restores the
saved mask on exit. Process-wide signal dispositions stay unchanged.

[Coverage](../HLD.md#4-coverage) identifies the phase for the remaining
console operations.
