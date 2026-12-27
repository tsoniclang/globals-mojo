# Addresses and descriptors

## Addresses

`address.ts` owns host, service, numeric family, resolver options, the
returned address list and scope id. Distinguish an unspecified family
from IPv4 and IPv6. Reject NUL in names and paths before entering C.
Numeric address conversion uses inet_pton and inet_ntop and never starts
a resolver. Preserve IPv6 scope identifiers on link-local addresses.
An invalid numeric address fails validation, and a predicate returns false.

`address.mojo` selects the Linux or Darwin libc layout at compile time.
Linux stores the address family in the first two bytes. Darwin stores a
length byte followed by a family byte. Both use the same IP address,
port and scope offsets. The native boundary translates the shared
V4MAPPED, ALL and ADDRCONFIG bits to host flags and reads the correct
address pointer from each addrinfo. Translate errors in host order.
Forward lookup calls getaddrinfo, reverse lookup calls getnameinfo.
Transfer the names or numeric address into one owned loop.work item.
Supply address family, socket kind, flags and port without speculative
lookups. Read the returned list in order, transfer its address values,
then freeaddrinfo once, including on conversion failure. Map EAI_NONAME
and EAI_NODATA to ENOTFOUND for both operations. Capture errno immediately
for EAI_SYSTEM. Preserve the other EAI codes. The service's
Tsonic wrapper owns ordering and first-result selection. No unbounded
cache of results. A late result releases all its storage.

`NativeAddress` is immutable after construction. A copy keeps one
binary address alive. Its family, port and scope are fixed-width fields,
so their accessors cannot fail. Formatting an IP address can fail in
inet_ntop. A Unix path on Linux has at most 107 pathname bytes plus the trailing
zero, or one initial zero and at most 107 further bytes in the Linux
abstract namespace. The abstract marker is part of the address.
Darwin has room for 103 bytes and a terminator. A leading NUL on
Darwin gives EAFNOSUPPORT, since no abstract namespace exists.
For a scoped IPv6 literal, separate the zone before inet_pton. Resolve a
name with if_nametoindex and retain the index. Unknown zones fail.

## Socket operations

`socket.ts` owns the addresses, operations and options exposed to
`connection.ts`. The native handle in `socket.mojo` owns one host
descriptor. An accepted handle starts with its own lifetime. Aliases
observe shutdown and close on that handle. An invalidated handle cannot
start another operation. No global handle map.

| Operation | Host implementation |
| --- | --- |
| Creation and bind | Linux uses SOCK_CLOEXEC and SOCK_NONBLOCK. Darwin sets both via fcntl before handing out the descriptor. Set reuse and IPv6-only options before bind. Use sockaddr_in, sockaddr_in6 or sockaddr_un with the exact active length. |
| Listen and accept | Supply the requested backlog. Linux uses accept4 with both flags. Darwin uses accept and the same setup as socket. Wait for read readiness after EAGAIN. |
| Connect | On EINPROGRESS wait for write readiness, then read SO_ERROR. Propagate a refused connection even when the wait succeeded. |
| Read and write | recv and send with MSG_NOSIGNAL. Retry EINTR. On EAGAIN retain the cursor and wait. Write all accepted bytes in order. An empty stream read from the system ends input. An empty write is already complete. |
| Datagram | recvmsg and sendmsg preserve the message boundary, zero-length payload and peer address. Never retry part of a datagram as a second one. |
| Names and options | getsockname and getpeername give the live endpoints. Apply getsockopt or setsockopt only for the requested option and family. |
| End and abort | shutdown of output leaves input live. Abort wakes both directions. A released descriptor is closed exactly once. Never retry close on EINTR on Linux. |

Select the host option numbers, message flags and field sizes in
`socket.mojo`. A failed descriptor setup closes that descriptor and
reports the original failure. For UDP disconnect, Darwin may report
a family or length error after disconnecting. Accept this only when
getpeername confirms the peer is gone. The multicast TTL and loop
controls on IPv4 use a byte on Darwin.

On Linux accept4 can report an aborted peer before returning an accepted
descriptor. Retry ECONNABORTED or EPROTO immediately, like EINTR. Propagate
resource exhaustion to the listening service which owns notification
and retry timing.

A short stream read should keep only its received data. For fewer than half
the reserved bytes, move a new list of precisely that length to the
caller. This small copy avoids holding a full read buffer for every
kept message. Return the original allocation for larger reads.
For `recvmsg`, copy exactly the received bytes at every size, including
empty datagrams. Keep the receiving buffer for the next call.
Try recv first. On 100 local connections a wait after a short read gives 64,567 replies/s against 62,117 with recv first, below the 5% threshold for extra state and poller calls.

For nonblocking stream reads the loop owns one `StreamBuffer` through
its native state, including on a worker thread. Allocate storage at
first use. Borrow it only during recv and extraction, never across a
wait or another call into the program. A short read copies the exact
count out, leaving storage ready for another read. EAGAIN also leaves
it ready. Larger reads, including a full read, transfer the storage
to the caller. The next read allocates again. Keep at most 65,536 bytes,
with larger requested limits using temporary storage. Loop teardown
releases any retained allocation.

The socket test retains 10,000 ten-byte stream messages read with a
65,536-byte limit on each of two concurrent loops under the address
checker. Check the actual combined list capacity, reuse across EAGAIN
and short reads, and transfer of ownership on a full read.

Use the host's device, inode and file type fields with a no-follow
directory lookup. A filesystem socket has an owned path
only after successful binding. Remove only that entry and only when
the server still owns it. Keep the directory descriptor for a relative
name, since the current directory can change. Save the device and inode
after bind. At close use fstatat without following symlinks and unlinkat
only after both numbers match a socket. A failed bind must never unlink
anything. An abstract address creates no filesystem entry.

The descriptor and any bound path share one native owner. Invalidate
the owner before `loop.interrupt(fd)`. Only then close the descriptor,
so another socket can reuse the number immediately. Readiness tasks keep
an alias through the retry. Cancellation ends the registration before
the last alias can disappear. This also permits a nonfallible final
release on an unregistered descriptor. Closing a socket a second time
does nothing.

The nonblocking primitives distinguish a null (would block) from an
empty byte list (end of a byte stream). A datagram carries its address
and bytes in a `NativePacket`. Moving its list into the receiving task
consumes it once. A received empty datagram still has a sender. Datagram
disconnect uses AF_UNSPEC. For TCP reset set SO_LINGER to an enabled
zero timeout before the close. Reuse, IPv6-only, keepalive, no-delay,
broadcast, multicast loop, TTL and group membership use the corresponding
Linux socket options. These are fallible operations, even if a setting
is already in effect.

## Idle check

`socketIdle` runs only on the owning loop. It peeks at one byte on a
stream descriptor using Linux MSG_PEEK and MSG_DONTWAIT. Retry EINTR.
Only EAGAIN means no readable data. A closed descriptor, end of input,
readable byte or any other error returns false. A negative probe
disqualifies the connection from reuse and never raises. It consumes
no bytes and registers no wait.

## Attempt and close limits

Try the resolved addresses in order. Give each attempt except the last
500 ms by default, the result of `net.getDefaultAutoSelectFamilyAttemptTimeout()`
on Node 26.13.1. The last attempt retains the system’s connect timeout.
On a failure or timeout cancel the readiness wait and close that socket
before beginning the next attempt. Never retry a failed TLS handshake as
a different address. Node’s public net implementation passes the chosen
attempt limit here after validating its own option.

The explicit close operation and a server ending an answer protect
completed writes. After the last queued write, allow 2,000 ms in total.
Send and flush the TLS close alert if applicable, then half-close the
descriptor with SHUT_WR. Read and discard through EOF to reduce the risk
of a Linux reset when a request body is still arriving. Use the single
reader queue. Re-arm readiness before each discard so even a continuously
writing peer gives the loop a turn. At expiry release the outstanding wait
and close the descriptor. The limit covers the whole sequence. It never
restarts after a read. Abort closes immediately. An HTTP client
which already received the complete response has nothing left to
deliver to its peer. It uses immediate [response completion](http.md#exchange)
without a half-close or drain.

A reset or an already disconnected peer during the final half-close
or discard ends that cleanup. It cannot invalidate a complete HTTP
response. At the syscall distinguish ECONNRESET and ENOTCONN by errno.
Application reads, writes and explicit output shutdown keep reporting
the original error. After both TLS close alerts have been exchanged,
the final descriptor shutdown is cleanup. The peer may have closed its
descriptor already. The initial transport EOF without an alert remains
an error. A reset before a complete message still fails it.

## Native rules and proof

The address converters use local storage and are safe on any thread.
Predicates have a result on invalid input. A conversion needing an
address reports an error instead. Resolver starters submit owned work
on the calling loop and give failures through the pending result.
A socket can have mutable aliases, so only its loop thread uses it.
The availability and closed queries inspect local state without failing.
Socket operations and registration can fail. Record errno before any
allocation or cleanup. No call retains a loan, invokes a program closure
or uses a second event loop. `socketDelay` only converts an unsigned
millisecond count to nanoseconds and calls `loop.sleep` on this thread.
The product fits in UInt64. There is no failing operation.

Check a blocked read and a short write with opposite directions active,
a refused connect, half-close, zero-byte datagram, reset and descriptor
reuse after cancellation. Compare IPv4 and IPv6 numeric conversions and
resolver errors. A worker completing after cancellation has no remaining
socket or address storage. The installed peer exercises an unanswered
close, a continuous sender, and delivery of a 1 MiB response to a peer
with an unread request body. A local queue with no more room for a
connection tests a timeout followed by a successful address.

Mojo 1.3.0 emits a release decrement and a final acquire fence on
both ArcPointer counts before freeing storage (`mojo build --emit llvm`,
`ArcPointer.__deinit__`). ThreadSanitizer with libtsan.so.2 reported
a race between a decrement and the free.

A successful client connect can precede readiness of the listening
descriptor. The native control uses the same nonblocking accept and
readiness retry as a service before checking the data transfer.

The native test runner uses the runtime built alongside the selected
`TSONIC_DRIVER`, just like an installed client. It adds a private package
initializer in its own temporary directory. The source runtime and the
installed library stay unchanged. The address tests in
`test/network/socket.mojo` include IPv6 scope, the abstract Unix namespace,
the family and port of each lookup result and the service name returned
by a reverse lookup.
