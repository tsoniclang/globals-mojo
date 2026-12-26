# Secure connections

## Provider and context

On first TLS use `src/system/openssl.mojo` makes sure libcrypto is
[initialized](../design.md#openssl-loader) before opening libssl locally.
Use the [host file names](../design.md#native-library-names) for OpenSSL 3.
Use RTLD_NOW and RTLD_NODELETE to keep the matching symbols
available until shutdown. Report the exact missing library or symbol.
A digest needs only libcrypto. Plain sockets need neither. No native
function marked infallible performs a library load. An established
handle stores the resolved operations it needs for use and cleanup.

`context.ts` owns role, server name, verification policy, trusted authorities,
client credentials, protocol versions and ALPN bytes. The native context
in `context.mojo` configures OpenSSL 3 and owns every reference it acquires.
The default client verifies the chain, validity dates and peer identity.
Use [SSL_CTX_set_default_verify_paths](https://docs.openssl.org/3.5/man3/SSL_CTX_load_verify_locations/)
when no authority is supplied. SSL_CERT_FILE and SSL_CERT_DIR participate
in that lookup. An explicit `ca` replaces the trust store. Install
the certificate chain and matching private key before accepting a peer.
Set the [verification name](https://docs.openssl.org/3.5/man3/SSL_set1_host/)
on the session's X509 verification parameters with
X509_VERIFY_PARAM_set1_host for DNS or X509_VERIFY_PARAM_set1_ip_asc
for a numeric address. Do not send SNI for an address.
Use TLS 1.2 or 1.3 with compression and renegotiation disabled.
For a caller which permits older version bounds, intersect its range
with these versions in `context.mojo`. Keep an empty intersection as
an unusable policy. This permits a credential to be prepared and checked
before any connection is attempted. Reject that policy before allocating
a session or installing a selection, with
`ERR_TLS_INVALID_PROTOCOL_VERSION`. No handshake may extend the given
upper bound. Test both entry points and a range spanning TLS 1.2.
[Verification](https://docs.openssl.org/3.5/man3/SSL_CTX_set_verify/)
is mandatory by default. With `rejectUnauthorized` false keep the
verification result and reason on the session even if the handshake
can proceed. The Node wrapper reports false from `authorized()` for
such a failure. Server client-certificate request and rejection are
independent settings.
The first handshake step of a strict client requires a configured
identity. Fail before writing a byte if that identity is missing.
Freeze it at the first step. A resumed client connection checks the
peer certificate against the new name or numeric address with
X509_check_host or X509_check_ip_asc before reporting success.
Require a successful stored verification result before a strict client
can accept resumption. The result describes the original trust store.
Keep a resumable session with its original client context and refuse
reuse by another context, even when both names match. No public
operation imports foreign sessions. An unverified client may explicitly
decline a name. It cannot
report the peer as authorized without verifying that name.
SNI for a DNS name and the verification
name have separate roles. An IP literal uses address verification.
Keep ALPN in wire order, reject an empty or overlong entry and return
the selected protocol. Server selection uses only the retained native
list in the handshake. A C callback catches errors before returning to C.

## Algorithm lists

`contextAlgorithms` accepts separate lists for older ciphers and TLS 1.3
suites. Send nonempty lists to SSL_CTX_set_cipher_list and
SSL_CTX_set_ciphersuites respectively. Leave the TLS 1.3 defaults intact
when that list is absent. If only TLS 1.3 suites are present, intersect
the allowed range with TLS 1.3 and check it at session creation.
OpenSSL ignores unknown names inside a list in which another name fits.
No match in either supplied list is `ERR_SSL_NO_CIPHER_MATCH`.
The caller determines the group of each entry. No provider parses
OpenSSL cipher expressions. Test a selection from each list, an
unmatched group and a TLS 1.3 selection with a TLS 1.2 maximum.

## Context lifetime

A native context owns OpenSSL's context pointer, its provider handles
and the resolved operations for use in a session, in C callbacks and
at final release. Only a checked dynamic symbol with its exact C calling
convention is retained. Its library outlives every call. Every path that
acquires a certificate, key, input BIO, session or stack resolves its
release operation first. Release partial acquisitions on all failures.
Supply credentials from owned text or bytes in memory. Do not write
them to intermediate files or prompt on the terminal. A private
context receives its final settings before the first session.
A standalone key is valid context input in Node 26.13.1. Install it
through SSL_CTX_use_PrivateKey. If the context already carries a leaf
certificate, also verify the pair with SSL_CTX_check_private_key. Return
ERR_OSSL_X509_KEY_VALUES_MISMATCH for a mismatched pair. A key alone
cannot authenticate a peer. Test it alone, paired and mismatched.
Configuration failures include the reason reported by OpenSSL when one
is available. In particular, truncated PKCS#12 input has a separate
decoding failure from an invalid passphrase.

A target exposing ticket keys uses OpenSSL's own operations. Query the
required size from SSL_CTX_ctrl and pass that exact number of opaque bytes
to its get and set calls. Reject a different size before changing state.
The native provider owns ticket protection and resumption.

In `context.mojo`, `for_session` sets the [OpenSSL session id context](https://docs.openssl.org/3.5/man3/SSL_CTX_set_session_id_context/)
for a server before `Session.create` calls `SSL_new` or `tlsSelect` calls
`SSL_set_SSL_CTX`. Both paths use the same context policy.
Use the 32 bytes of SHA-256 over one byte each for requesting and
requiring client authentication (0 or 1), then the DER of each explicit
client authority in supplied order. Discard the input after setup.
Equivalent policies must agree across processes using shared ticket
keys. A policy change requires fresh authentication. Keep the SSL
object's inherited id unchanged so SSL_set_SSL_CTX installs the selected
context's id during ClientHello processing, before resumption.

## Server selection

`selection.mojo` handles the OpenSSL ClientHello and ALPN calls.
Each SSL keeps its own selection state. If a Tsonic server needs to
choose a context or protocol, the
[ClientHello callback](https://docs.openssl.org/3.5/man3/SSL_CTX_set_client_hello_cb/)
copies only the offered name and protocol extensions and returns
SSL_CLIENT_HELLO_RETRY. Tsonic can now run its selector on the loop,
including waiting for the selected context. No application code runs
on a C stack. The second callback continues with the recorded answer.
Never allow an unoffered protocol to be chosen.

SSL_set_SSL_CTX changes the certificate. Explicitly install the selected
trust store, client-certificate request and verification policy, minimum
and maximum versions and options on that SSL. Keep the server's fixed
ALPN list across an SNI context switch. Only a protocol selected by
the ALPN callback replaces that list for the session. The session
retains its initial and selected contexts until OpenSSL has released
all references. An ALPN callback reads only the negotiated server list
and the client's offered bytes and returns a matching protocol or the
configured refusal. Callback failures return through the C status.

## One driver per connection

Bind two memory BIOs to SSL. Transfer each reference once. All socket
traffic follows the [same descriptor path](socket.md) with MSG_NOSIGNAL.
One driver owns the session and serializes handshake, input, writes
and shutdown. A `Shared<Secure>` holds its socket, native session,
read and write order and input generation as one lifetime. Pending
operations retain one handle. Output retirement also belongs to the
connection outside the driver and therefore remains a separate
shared signal. The driver uses no outstanding loan while waiting.

1. Clear the thread's OpenSSL error queue before the next operation.
   Call SSL_get_error on the same thread immediately after a failed
   operation. Do not perform another library operation in between.
2. Drain the output BIO after each step, including an alert. Keep
   unaccepted bytes until written. On WANT_READ, obtain ciphertext
   and feed the input BIO. On WANT_WRITE, flush pending output and
   retry. An incoming record may require another outgoing record.
3. Keep a pending plaintext write in owned storage. A retry after
   WANT_READ or WANT_WRITE uses exactly the same length and bytes.
   Set SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER if the backing address can
   move. Advance only by the confirmed count after success, including
   partial success. See [SSL_write](https://docs.openssl.org/3.5/man3/SSL_write/).
4. Leave incoming post-handshake messages in the socket receive buffer
   until a reader or a write that needs input takes them. Reading beside
   each write could also take application bytes and require a queue.
   A writer that never takes input cannot use a ticket for later resumption.
   An orderly close drains the socket to the peer's end within the
   [close limit](socket.md#attempt-and-close-limits). This keeps unread
   tickets from causing a reset that could cut off earlier writes.
5. On orderly local end, send close_notify and flush. Follow the
   [shared bounded half-close](socket.md#attempt-and-close-limits).
   A successful SSL_shutdown result of one proves that the peer's alert
   has been received. Only after flushing the outgoing bytes, treat the
   subsequent descriptor shutdown as cleanup in this case. Without a
   received alert an explicit end retains its original error rule.
   No response alert is required before abandoning the read side
   ([RFC 8446 §6.1](https://www.rfc-editor.org/rfc/rfc8446#section-6.1)).
   While the application still consumes input, read through outstanding
   data and final tickets until the peer’s close_notify.
   Pass the plaintext through the same [short read](socket.md#socket-operations)
   storage rule as an ordinary socket. The native TLS test links the
   runtime for that shared socket module.
   SSL_ERROR_ZERO_RETURN ends TLS input. A transport EOF without the
   alert is truncation, reported by OpenSSL 3 as SSL_ERROR_SSL with
   SSL_R_UNEXPECTED_EOF_WHILE_READING. Report ECONNRESET to the reader.
   HTTP alone knows whether its message is already complete.
   Do not enable IGNORE_UNEXPECTED_EOF.
   Follow [SSL_shutdown](https://docs.openssl.org/3.5/man3/SSL_shutdown/)
   and [SSL_get_error](https://docs.openssl.org/3.5/man3/SSL_get_error/).

A server limits the entire handshake to 120 seconds including a
suspended selector. This private default follows Node 26.13.1’s server
handshake timeout. Expiry cancels establishment, aborts the connection
and reports `ERR_TLS_HANDSHAKE_TIMEOUT`. HTTP header and request limits
are separate. A failed handshake drains and sends any queued alert before closing.
An alert write failure never hides the original handshake error.
Abort cancels waits and releases ownership without awaiting the peer.
An HTTP client finishing a complete response on a connection that
cannot be reused submits close_notify while nonblocking writes make
progress. It then closes the descriptor immediately. No peer reply
or new writable registration is needed after this response.
When HTTP retires output, discard further protocol output from reads.
Sending anything after a partial record, including a KeyUpdate reply,
would corrupt the stream. Do not send a shutdown alert on that path.
Never attempt shutdown after a fatal TLS error. Free SSL, any unattached
BIO, certificates and context once, including failed setup paths.

## Connection reuse

`tlsIdle` checks that the handshake has finished without failure.
Require no shutdown flags, no SSL_has_pending result and no pending
bytes in either memory BIO. Use the session's already resolved
operations on the owning thread. None of these inspections can fail.
Even a delayed TLS 1.3 session ticket or KeyUpdate can make the
transport appear busy. Discard such a candidate. Never
process records during the probe. Retain the existing session and
BIOs through an accepted transfer.

## Native rules and proof

The session and context belong to one loop. No application callback
runs from a native function. Configuration, handshake, data operations
and shutdown are fallible. Inspection of stored flags, handle movement
and releasing owned references require no load or system call that can
change the result. They are total. No borrowed buffer survives a call.

Use an ephemeral local certificate to test success, wrong name, missing
trust, explicit rejection settings, split records, ALPN, short writes
with retries, alert EOF, abrupt EOF and abort during handshake. With
TLS 1.3 tickets enabled, write 1 MiB without reading and close in order.
A peer that waits 200 ms before reading must receive every byte and
the close alert without a reset. Test each role against Node and the local
OpenSSL s_server and s_client peers with TLS 1.2 and 1.3. Cover expiry,
self-signing, explicit trust, client certificates, ALPN with and without
a match, a suspended selector, and switching between contexts with
different client-certificate policies. With a trusted client certificate
check a second connection under both optional and required verification
for both versions. Compare the selected server's session id context
against an independent digest of the policy and authority.
Exercise one byte and 16 KiB
records and close after each handshake flight.
Verify that failure releases the listener, connection,
BIOs and credentials.

`test/network/peers.mjs` binds only the loopback address on a port
chosen by the kernel. The installed client verifies the local authority
and a DNS identity, negotiates an application protocol, sends a request
and reads the response through the close alert. The installed server
awaits the selector and a client certificate, reads both short and
full-sized records and acknowledges the complete body. The selector
must preserve both the offered protocols and the server name across a
suspension. Verify cancellation while resolution or selection is pending.
A separate native test disconnects at the handshake flights in memory.
