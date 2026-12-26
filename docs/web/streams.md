# Byte streams

The [common interface](https://github.com/tsoniclang/globals-js/blob/main/docs/web/streams.md)
defines the public methods, callback arguments, option fields and
defaults. Tsonic owns the queues, callbacks, locks, task results and
stream transitions. All calls stay on the program thread.

## Module ownership

The entry `src/streams.ts` forwards the public names. The following
files belong to `src/streams`.

| Source | Responsibility |
| --- | --- |
| `wait` | Lists of current waiters on shared loop signals |
| `model` | Shared queue strategies, pipe options, callback records and read result |
| `read` | Readable states, queue, controller and reader |
| `source` | Source callbacks and sequence production |
| `readable` | Readable endpoint, lifetime and iteration |
| `write` | Writable states, requests, controller and writer |
| `writable` | Sink callback delivery and the writable endpoint |
| `pipe` | Copying to another stream, signal cancellation and propagation of failure |
| `branches` | A single reader supplying the two branches of a tee |
| `transform` | The writable and readable sides of a transform |
| `input` | Position and completion of one input to a codec |
| `compression` | Streaming compression and expansion through zlib |
| `brotli` | Brotli expansion |

## State, access and suspension

Each mutable queue has one owner in `Shared<Mutex<...>>`. A controller
shares the state of a queue. An endpoint also owns the task that drives
the queue. Its reader or writer keeps that owner alive. The driver
itself only holds the queue and its own callbacks. A driver never holds
its own task. Copies of endpoints, ports and controllers share the
original state. Reading from a queue transfers the chunk to the consumer.

Inspect or update the queue under its guard. Take the next action, then
release the guard before invoking a callback, releasing an owner that
might run a hook, or waiting. A waiter records one runtime `Signal` while
still holding the guard. A pipe or tee can register the same signal on two
waiter lists. Either change wakes the operation. Registration and removal
never hold both list guards together. Import the signal type and
its three operations from [events/wake](events.md#local-signal).
The private `streams/wait` module exports `Waiters` and `Monitor`.
Network tasks use the same lists and signals.
The `next` overload taking a signal registers that same signal on a
waiter list so another task can wake it without acquiring the list.
These names are internal to a provider.
A token compares its slot and generation. It awaits that signal once. Any change that
could satisfy its condition wakes it on the same loop. The wake never
invokes program code during the update. Check the condition again on
resumption. Closing the wait removes its registration. Wakes after
removal cannot address a different registration. There is no polling,
private scheduler, worker or platform callback for stream operations.

A single callback driver serializes the start, pull and cancellation of
a source or the writes, close and abort of a sink. It moves the installed
callbacks from their declaration object. The end of the driver releases
all remaining callbacks, including a callback that was never invoked.
A callback failure sets the terminal error and wakes every waiter.
Only the first terminal transition takes effect.

## Readable

The read queue stores owned chunks and a high water mark, one by
default. The desired size is the mark less the number of queued chunks.
A pending reader also creates demand at a zero mark. An empty pull
that produces no data waits for a subsequent demand or queue change.
It does not repeatedly call the user. A stream without a pull callback
waits for its controller. A byte source contributes one chunk. A sequence
advances only when there is demand. Closing, failure or cancellation
releases the sequence and ends its pending step.

One reader owns the lock. Copies of the reader share its registration.
A second acquisition gives `ERR_STREAM_LOCKED`. Releasing the lock
invalidates every copy of that registration, leaving the stream's
data in place. A close request leaves queued data available. The last
chunk changes a closing stream to closed and wakes `closed()`. Failure
discards remaining data and rejects reads. Cancellation discards the
queue and runs the source cancellation once. A read in progress keeps
its source alive, even after the original stream and reader variables
are released. A wait on an open stream with no producer stays pending
until the controller delivers, the stream ends, or the task closes.

`values()` obtains the lock before returning the async sequence.
Exhaustion releases it. Early close requests cancellation and unlocks
without suspending in the finalizer. A body lifetime supplied by fetch
stays with stream, reader, outstanding operations, iterator, pipe or
branches until their final release.

## Writable

A writer has an exclusive lock with the same rules as a reader. Writes
queue in order, transferring one chunk each. Completion of the sink
callback resolves that write. A write that reports a controller error
can complete before the next write sees the error. An error of the
callback itself rejects that write too. Desired size counts both pending
and active writes. Ready waits for positive capacity or closure and
fails on error. Close follows all previous writes. Abort signals the
controller's signal, rejects remaining writes and waits for the sink's
abort. An outstanding write owns its wait and the source until the
sink answers or the task closes.

## Pipes and branches

Acquire both locks before piping. Wait for destination capacity and
transfer one chunk at a time, waiting for completion before pulling
again. A source failure aborts the destination. A destination failure
cancels the source. Normal end closes the destination. Honor each
`prevent` field independently. An abort signal wakes a pending pipe
and applies the same cancellation rules. The pipe closes its listener
and releases both locks on every exit. `pipeThrough` retains the piping
task with the returned readable side. A chain therefore bounds its
in-flight chunks by the connected queue capacities and one current
chunk per pipe.

A tee holds the one source reader. The two endpoints share the source
task. It keeps a weak reference to each branch, so an abandoned branch
cannot accumulate a queue while its sibling is being read. Demand from either live branch can
advance it. If both branches are live, copy the current chunk once so
the two consumers cannot mutate one another's data. End only a cancelled
branch until both have cancelled. Normal completion and failure reach
both live branches.

## Transform and compression

The transform controller joins one input queue to one output queue.
Run start once. Allow transformation when the output has capacity
or an outstanding read, including an output mark of zero. Enqueue
transfers an owned chunk. The default transformation forwards the
input unchanged. Run flush before closing the output. Error fails both
sides. Terminate closes the readable side and rejects further writes.
A failure that occurs after one side's owner has been released still
reaches a wait held by the other side.

Open zlib and the Brotli decoder on first use with `RTLD.NOW | RTLD.NODELETE`.
Each codec owns its context and handle through the final call. Keeping the
library mapped avoids loading it again for the next operation.

Compression and decompression use the same endpoints. Validate the
format in Tsonic before creating native state. The format selects
gzip, zlib or raw DEFLATE framing. A private native context owns the
state of one zlib stream at a stable address. The native file loads
[the host zlib library](../design.md#native-library-names) and checks the structure size with the initialization
call. A short final input and bytes after the end are errors. Supply chunks in order. Finish on flush,
release on error, cancellation or dropping the final owner. Never
retain a borrowed buffer after the native operation returns.

## Checks

Run the common clients for every method, with additional checks of
release during a pending operation, two aliases to a lock, high water
mark zero, backpressure in a chain, early termination, cancellation
during pipe, errors of a user callback, independent tee buffers,
truncated data and all three compression formats. Check that a
closed wait does not leave a registration in the loop.

## Fetch content codings

The private decoder for HTTP uses the same zlib contexts as the public
streams. The Brotli streaming decoder in `streams/brotli.mojo` owns
its lazy library and each native state. Feed each owned input once with `put`. The web adapter
holds the bytes. The shared native `streams/input.mojo` records the
offset, completion or failure. Each pull borrows the current input.
A call of `next` returns one nonempty piece or null when the input has
been consumed. Repeating a call after a terminal result preserves that
result. Never retain a pointer to either buffer between calls. Check
truncation on final input. No streaming stage limits cumulative output.

Fetch advances the decoder only when asked for another chunk.
CompressionStream and DecompressionStream use the same pull interface
with the ordinary transform backpressure. They may have one output
piece ready while waiting for demand. This lets a write that is finished
return without waiting for an additional read. The Node adapter uses
the same Brotli decoder with its configured chunk size. The Web adapter
rejects bytes after the first Brotli stream. The Node adapter ignores
those bytes, including data arriving in a later write.

Use a single member for DecompressionStream. HTTP gzip and Node gunzip
accept successive gzip members. At a member boundary, stop when the next
byte is zero. Otherwise reset the native inflater with its gzip window
unchanged. It checks the next header and keeps any partial header
between calls. An incomplete following member fails like the first.
This private operation leaves the formats of CompressionStream and
DecompressionStream unchanged.

### Codec options shared with node:zlib

The native input and both decoders also serve node-mojo from these
same files. A configuration passed to the zlib owner selects framing,
level, strategy, window, memory, dictionary, output chunk size and
flush operations. Defaults for the web streams stay here. The Node
adapter supplies its settings and receives the corresponding codec
error codes. A dictionary must stay valid through the native call
that installs it. A zlib stream stays at a stable address even when
the owner moves into a worker. A partially used codec can be destroyed
without a final flush. The caller owns output limits and delivery.

### Files of streams

- `src/streams.ts`
- `src/streams/__init__.mojo`
- `src/streams/branches.ts`
- `src/streams/brotli.mojo`
- `src/streams/brotli.rules.json`
- `src/streams/brotli.ts`
- `src/streams/compression.mojo`
- `src/streams/compression.rules.json`
- `src/streams/compression.ts`
- `src/streams/input.mojo`
- `src/streams/model.ts`
- `src/streams/pipe.ts`
- `src/streams/read.ts`
- `src/streams/readable.ts`
- `src/streams/source.ts`
- `src/streams/transform.ts`
- `src/streams/wait.ts`
- `src/streams/writable.ts`
- `src/streams/write.ts`
