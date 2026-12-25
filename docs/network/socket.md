# Addresses and descriptors

## Addresses

`address.ts` owns host, service, numeric family, resolver options, the
returned address list and scope id. Distinguish an unspecified family
from IPv4 and IPv6. Reject NUL in names and paths before entering C.
Numeric address conversion uses inet_pton and inet_ntop and never starts
a resolver. Preserve IPv6 scope identifiers on link-local addresses.
An invalid numeric address fails validation, and a predicate returns false.

`address.mojo` uses glibc (tested with 2.43 on Linux x86-64).
Forward lookup calls getaddrinfo, reverse lookup calls getnameinfo.
Transfer the names or numeric address into one owned loop.work item.
Supply address family, socket kind, flags and port without speculative
lookups. Read the returned list in order, transfer its address values,
then freeaddrinfo once, including on conversion failure. Preserve
EAI codes and capture errno immediately for EAI_SYSTEM. The service's
Tsonic wrapper owns ordering and first-result selection. No unbounded
cache of results. A late result releases all its storage.

`NativeAddress` is immutable after construction. A copy keeps one
binary address alive. Its family, port and scope are fixed-width fields,
so their accessors cannot fail. Formatting an IP address can fail in
inet_ntop. A Unix path has at most 107 pathname bytes plus the trailing
zero, or one initial zero and at most 107 further bytes in the Linux
abstract namespace. The abstract marker is part of the address.
For a scoped IPv6 literal, separate the zone before inet_pton. Resolve a
name with if_nametoindex and retain the index. Unknown zones fail.

## Socket operations

`socket.ts` owns the addresses, operations and options exposed to
`connection.ts`. The native handle in `socket.mojo` owns one Linux
descriptor. An accepted handle starts with its own lifetime. Aliases
observe shutdown and close on that handle. An invalidated handle cannot
start another operation. No global handle map.

| Operation | Linux implementation |
| --- | --- |
| Creation and bind | socket with SOCK_CLOEXEC and SOCK_NONBLOCK. Set reuse and IPv6-only options before bind. Use sockaddr_in, sockaddr_in6 or sockaddr_un with the exact active length. |
| Listen and accept | Supply the requested backlog. Use accept4 with both flags. Wait for read readiness after EAGAIN. |
| Connect | On EINPROGRESS wait for write readiness, then read SO_ERROR. Propagate a refused connection even when the wait succeeded. |
| Read and write | recv and send with MSG_NOSIGNAL. Retry EINTR. On EAGAIN retain the cursor and wait. Write all accepted bytes in order. An empty stream read from the system ends input. An empty write is already complete. |
| Datagram | recvmsg and sendmsg preserve the message boundary, zero-length payload and peer address. Never retry part of a datagram as a second one. |
| Names and options | getsockname and getpeername give the live endpoints. Apply getsockopt or setsockopt only for the requested option and family. |
| End and abort | shutdown of output leaves input live. Abort wakes both directions. A released descriptor is closed exactly once. Never retry close on EINTR on Linux. |

Linux only details include descriptor flags, socket structures, option
numbers, MSG_NOSIGNAL and accept4. A filesystem socket has an owned path
only after successful binding. Remove only that entry and only when
the server still owns it. An abstract address creates no filesystem entry.

## Native rules and proof

The address converters use local storage and are safe on any thread.
Predicates have a result on invalid input. A conversion needing an
address reports an error instead. Resolver starters submit owned work
on the calling loop and give failures through the pending result.
A socket can have mutable aliases, so only its loop thread uses it.
The availability and closed queries inspect local state without failing.
Socket operations and registration can fail. Record errno before any
allocation or cleanup. No call retains a loan, invokes a program closure
or uses a second event loop.

Check a blocked read and a short write with opposite directions active,
a refused connect, half-close, zero-byte datagram, reset and descriptor
reuse after cancellation. Compare IPv4 and IPv6 numeric conversions and
resolver errors. A worker completing after cancellation has no remaining
socket or address storage.

The native test runner uses the runtime built alongside the selected
`TSONIC_DRIVER`, just like an installed client. It adds a private package
initializer in its own temporary directory. The source runtime and the
installed library stay unchanged. The address tests in
`test/network/socket.mojo` include IPv6 scope, the abstract Unix namespace,
ordered lookup results and the service name returned by a reverse lookup.
