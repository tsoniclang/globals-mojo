# Secure connections

## Provider and context

`openssl.mojo` opens `libcrypto.so.3` and `libssl.so.3` locally on first
use of the corresponding operation. Tested with OpenSSL 3.5.5.
Linux only uses RTLD_NOW and RTLD_NODELETE to keep the matching symbols
available until shutdown. Report the exact missing library or symbol.
A digest needs only libcrypto. Plain sockets need neither. No native
function marked infallible performs a library load. An established
handle stores the resolved operations it needs for use and cleanup.

`tls.ts` owns role, server name, verification policy, trusted authorities,
client credentials, protocol versions and ALPN bytes. The native context
in `tls.mojo` configures OpenSSL 3 and owns every reference it acquires.
Use system trust roots unless the caller supplies authorities. Install
the certificate chain and matching private key before accepting a peer.
A client verifies the chain and sets the verification name with
[SSL_set1_host](https://docs.openssl.org/3.5/man3/SSL_set1_host/).
Reject an empty required name. SNI for a DNS name and the verification
name have separate roles. An IP literal uses address verification.
Keep ALPN in wire order, reject an empty or overlong entry and return
the selected protocol. Server selection uses only the retained native
list in the handshake. A C callback catches errors before returning to C.

## One driver per connection

Bind two memory BIOs to SSL. Transfer each reference once. All socket
traffic follows the [same descriptor path](socket.md) with MSG_NOSIGNAL.
One driver owns the session and serializes handshake, input, writes
and shutdown. The driver uses no outstanding loan while waiting.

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
4. Process incoming post-handshake messages even during output. Run
   SSL_read_ex for available records, including new session tickets,
   and preserve application bytes in read order under backpressure.
   A ticket does not constitute a read of application data.
5. On orderly end, send close_notify and flush. Continue reading through
   outstanding data and final tickets until the peer's close_notify.
   SSL_ERROR_ZERO_RETURN ends TLS input. A transport EOF without the
   alert is truncation, reported by OpenSSL 3 as SSL_ERROR_SSL with
   SSL_R_UNEXPECTED_EOF_WHILE_READING. Do not enable IGNORE_UNEXPECTED_EOF.
   Follow [SSL_shutdown](https://docs.openssl.org/3.5/man3/SSL_shutdown/)
   and [SSL_get_error](https://docs.openssl.org/3.5/man3/SSL_get_error/).

Abort cancels waits and releases ownership without awaiting the peer.
Never attempt shutdown after a fatal TLS error. Free SSL, any unattached
BIO, certificates and context once, including failed setup paths.

## Native rules and proof

The session and context belong to one loop. No application callback
runs from a native function. Configuration, handshake, data operations
and shutdown are fallible. Inspection of stored flags, handle movement
and releasing owned references require no load or system call that can
change the result. They are total. No borrowed buffer survives a call.

Use an ephemeral local certificate to test success, wrong name, missing
trust, explicit rejection settings, split records, ALPN, session tickets
on a writer, short writes with retries, alert EOF, abrupt EOF and abort
during handshake. Verify that failure releases the listener, connection,
BIOs and credentials.
