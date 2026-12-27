from src.network.context import (
    NativeContext, tlsContext, contextSystem, contextCertificates, contextKey, contextAlpn,
    setContextTickets, contextTickets, contextPfx, contextAlgorithms
)
from src.network.tls import (
    NativeSession, tlsSession, tlsName, tlsStatus, tlsHandshake, tlsSelect, tlsTake, tlsFeed, tlsRead,
    tlsIdle, tlsWrite, tlsAlpn, tlsAuthorized, tlsOfferedName, tlsOfferedProtocols,
    tlsShutdown, resume_from
)


def check(test: Bool, label: String) raises:
    if not test:
        raise Error(label)


def context(server: Bool, version: Int32) raises -> NativeContext:
    var cfg = tlsContext(server, False, True, version, version)
    contextAlpn(cfg, [2, 104, 50])
    with open("cert.pem", "r") as file:
        contextCertificates(cfg, file.read(), not server)
    if server:
        with open("key.pem", "r") as file:
            contextKey(cfg, file.read(), "")
    return cfg


def transfer(source: NativeSession, destination: NativeSession) raises:
    var bytes = tlsTake(source)
    if bytes:
        tlsFeed(destination, Span(bytes))


def handshake(server: NativeSession, client: NativeSession, chosen: NativeContext) raises:
    var ready = False
    var accepted = False
    for _ in range(10):
        if not ready:
            ready = tlsHandshake(client)
        transfer(client, server)
        if not accepted:
            accepted = tlsHandshake(server)
            if tlsStatus(server) == 11:
                check(tlsOfferedName(server) == "localhost", "SNI")
                var offered = tlsOfferedProtocols(server)
                check(len(offered) == 3, "ALPN offer")
                tlsSelect(server, chosen, offered^, True)
                accepted = tlsHandshake(server)
        transfer(server, client)
        if accepted and ready:
            return
    raise Error("handshake stalled")


def roundtrip(version: Int32) raises:
    var initial = tlsContext(True, True, True, 0x303, 0x304)
    var selected = context(True, version)
    var server = tlsSession(initial, True)
    var client = tlsSession(context(False, version), False)
    tlsName(client, "localhost", False, "localhost")
    handshake(server, client, selected)
    check(tlsAuthorized(client), "the local authority verifies the peer")
    check(tlsAlpn(client) == "h2" and tlsAlpn(server) == "h2", "negotiated ALPN")
    var data = Array[UInt8, 4](fill=5)
    check(tlsWrite(client, Span(data), 0) == 4, "write")
    check(not tlsIdle(client), "pending TLS output")
    transfer(client, server)
    check(not tlsIdle(server), "pending encrypted input")
    check(len(tlsRead(server, 1).value()) == 1 and not tlsIdle(server), "pending plaintext")
    var got = tlsRead(server, 16)
    check(got and len(got.value()) == 3 and got.value()[1] == 5, "read")
    check(got.value().capacity() == 3, "short TLS read")
    check(tlsIdle(server), "empty session")
    check(not tlsShutdown(client), "waiting for peer")
    check(not tlsIdle(client), "shutdown session")
    transfer(client, server)
    check(len(tlsRead(server, 16).value()) == 0, "end")
    check(tlsShutdown(server), "orderly end")
    transfer(server, client)
    check(len(tlsRead(client, 16).value()) == 0, "end")
    check(tlsShutdown(client), "orderly end")


def credentials(cfg: NativeContext, cert: String) raises:
    with open(cert, "r") as file:
        contextCertificates(cfg, file.read(), False)
    with open("key.pem", "r") as file:
        contextKey(cfg, file.read(), "")


def trust(cfg: NativeContext, cert: String) raises:
    with open(cert, "r") as file:
        contextCertificates(cfg, file.read(), True)


def basicHandshake(server: NativeSession, client: NativeSession) raises:
    var ready = False
    var accepted = False
    for _ in range(10):
        if not ready:
            ready = tlsHandshake(client)
        transfer(client, server)
        if not accepted:
            accepted = tlsHandshake(server)
        transfer(server, client)
        if accepted and ready:
            return
    raise Error("handshake stalled")


def refused(version: Int32, cert: String, ca: String, name: String, code: String) raises:
    var cfg = tlsContext(True, False, True, version, version)
    credentials(cfg, cert)
    var server = tlsSession(cfg, False)
    var peer = tlsContext(False, False, True, version, version)
    if ca:
        trust(peer, ca)
    else:
        contextSystem(peer)
    var client = tlsSession(peer, False)
    tlsName(client, name, False, name)
    try:
        basicHandshake(server, client)
        raise Error("bad certificate accepted")
    except problem:
        check(String(problem).startswith(code), String(problem))
    var alert = tlsTake(client)
    check(len(alert) > 0, "missing handshake alert")


def optional(version: Int32) raises:
    var server = tlsSession(context(True, version), False)
    var peer = tlsContext(False, False, False, version, version)
    contextSystem(peer)
    contextAlpn(peer, [2, 104, 51])
    var client = tlsSession(peer, False)
    tlsName(client, "localhost", False, "localhost")
    basicHandshake(server, client)
    check(not tlsAuthorized(client), "limited verification")
    check(tlsAlpn(client) == "", "nonoverlapping ALPN")
    var bytes = List[UInt8](length=16384, fill=42)
    check(tlsWrite(server, Span(bytes), 0) == 16384, "large record")
    transfer(server, client)
    var response = tlsRead(client, 16384)
    check(response and response.value() == bytes, "large read")
    check(tlsWrite(client, Span(bytes)[:1], 0) == 1, "small record")
    transfer(client, server)
    check(len(tlsRead(server, 1).value()) == 1, "small read")
    tlsFeed(server, Span(bytes)[:0])
    try:
        _ = tlsRead(server, 1)
        raise Error("missing close_notify accepted")
    except problem:
        check(String(problem).startswith("ECONNRESET"), String(problem))


def clientAuth(version: Int32, present: Bool) raises:
    var initial = tlsContext(True, False, True, version, version)
    var selected = tlsContext(True, True, True, version, version)
    trust(selected, "ca.pem")
    credentials(selected, "signed.pem")
    var server = tlsSession(initial, True)
    var cfg = tlsContext(False, False, True, version, version)
    contextAlpn(cfg, [2, 104, 50])
    trust(cfg, "ca.pem")
    if present:
        credentials(cfg, "signed.pem")
    var client = tlsSession(cfg, False)
    tlsName(client, "localhost", False, "localhost")
    if present:
        handshake(server, client, selected)
        check(tlsAuthorized(server) and tlsAuthorized(client), "mutual verification")
    else:
        try:
            handshake(server, client, selected)
            raise Error("missing client identity accepted")
        except problem:
            check(String(problem).startswith("ERR_TLS_PROTOCOL"), String(problem))


def checkPolicy(server: NativeSession, strict: Bool) raises:
    ref lib = server.state[].active.state[].library.tls()
    var session = lib.get_function[Int]("SSL_get_session")
    var get = lib.get_function[Int]("SSL_SESSION_get0_id_context")
    var current = session(server.state[].ssl)
    check(current != 0, "server session")
    var length = UInt32(0)
    var address = get(current, Pointer(to=length))
    check(address != 0 and length == 32, "session id context length")
    var bytes = Pointer[UInt8, ImmUnsafeAnyOrigin](unsafe_from_address=address)
    with open("policy-1" if strict else "policy-0", "r") as file:
        var expected = file.read_bytes()
        for i in range(32):
            check(bytes[unsafe_offset=i] == expected[i], "selected client certificate policy")


def reconnect(version: Int32, strict: Bool) raises:
    var initial = tlsContext(True, False, False, version, version)
    var server = tlsContext(True, True, strict, version, version)
    trust(server, "ca.pem")
    trust(server, "cert.pem")
    credentials(server, "signed.pem")
    var peer = context(False, version)
    trust(peer, "ca.pem")
    credentials(peer, "signed.pem")
    var first = tlsSession(peer, False)
    tlsName(first, "localhost", False, "localhost")
    var accepted = tlsSession(initial, True)
    handshake(accepted, first, server)
    check(tlsAuthorized(first) and tlsAuthorized(accepted), "first mutual verification")
    checkPolicy(accepted, strict)
    _ = tlsRead(first, 1)  # Process post-handshake tickets.
    _ = tlsShutdown(first)
    transfer(first, accepted)
    _ = tlsShutdown(accepted)
    transfer(accepted, first)
    _ = tlsShutdown(first)
    var again = tlsSession(peer, False)
    tlsName(again, "localhost", False, "localhost")
    resume_from(again, first)
    var next = tlsSession(initial, True)
    handshake(next, again, server)
    check(tlsAuthorized(again) and tlsAuthorized(next), "second mutual verification")
    var reused = peer.state[].library.tls().get_function[Int32]("SSL_session_reused")
    check(reused(again.state[].ssl) == 1, "expected authenticated resumption")
    checkPolicy(next, strict)


def bundles() raises:
    var c = tlsContext(True, False, True, 0x303, 0x304)
    var d = tlsContext(True, False, True, 0x303, 0x304)
    var keys = contextTickets(c)
    setContextTickets(d, Span(keys))
    check(contextTickets(d) == keys, "ticket transfer")
    try:
        setContextTickets(d, Span(keys)[:1])
        raise Error("bad length")
    except error:
        check(String(error).startswith("ERR_INVALID_ARG_VALUE") and
              String(len(keys)) in String(error), "ticket length")
    check(contextTickets(d) == keys, "wrong length changed keys")
    contextAlgorithms(c, "DEFAULT", "TLS_AES_128_GCM_SHA256", "ecdsa_secp256r1_sha256:rsa_pss_rsae_sha256", "P-256")
    with open("identity.p12", "r") as file:
        var pfx = file.read_bytes()
        contextPfx(c, Span(pfx), "fixture")
    var server = tlsSession(c, False)
    var peer = context(False, 0x304)
    var client = tlsSession(peer, False)
    tlsName(client, "127.0.0.1", True, "")
    basicHandshake(server, client)
    check(tlsAuthorized(client), "address verification")
    try:
        contextCertificates(d, "bad", False)
        raise Error("bad cert")
    except error:
        check(String(error).startswith("ERR_OSSL_PEM_NO_START_LINE"), String(error))


def missingName(version: Int32) raises:
    var cfg = context(False, version)
    var client = tlsSession(cfg, False)
    try:
        _ = tlsHandshake(client)
        raise Error("missing identity silently accepted")
    except problem:
        check(String(problem).startswith("ERR_TLS_INVALID_STATE"), String(problem))
    try:
        _ = tlsRead(client, 1)
        raise Error("implicit handshake accepted")
    except problem:
        check(String(problem).startswith("ERR_TLS_INVALID_STATE"), String(problem))
    check(len(tlsTake(client)) == 0, "anonymous verified ClientHello")
    var explicit = tlsContext(False, False, False, version, version)
    var unverified = tlsSession(explicit, False)
    check(not tlsHandshake(unverified) and len(tlsTake(unverified)) > 0, "explicit verification policy")


def resume(version: Int32, name: String) raises:
    var one = context(True, version)
    var two = context(True, version)
    var keys = contextTickets(one)
    setContextTickets(two, Span(keys))
    var cfg = context(False, version)
    var first = tlsSession(cfg, False)
    tlsName(first, "localhost", False, "localhost")
    var original = tlsSession(one, False)
    basicHandshake(original, first)
    _ = tlsRead(first, 1)  # consume any post-handshake tickets
    ref lib = cfg.state[].library.tls()
    var reused = lib.get_function[Int32]("SSL_session_reused")
    _ = tlsShutdown(first)
    transfer(first, original)
    _ = tlsShutdown(original)
    transfer(original, first)
    _ = tlsShutdown(first)
    var resumed = tlsSession(cfg, False)
    tlsName(resumed, name, False, "localhost")
    resume_from(resumed, first)
    var next = tlsSession(two, False)
    if name == "localhost":
        basicHandshake(next, resumed)
        check(tlsAuthorized(resumed), "resumed verification")
    else:
        try:
            basicHandshake(next, resumed)
            raise Error("wrong identity accepted on resumption")
        except error:
            check(String(error).startswith("ERR_TLS_CERT_ALTNAME_INVALID"), String(error))
    check(reused(resumed.state[].ssl) == 1, "second server did not resume")


def changedTrust(version: Int32, strict: Bool) raises:
    var server = context(True, version)
    var peer = tlsContext(False, False, strict, version, version)
    if strict:
        trust(peer, "cert.pem")
    else:
        contextSystem(peer)
    var first = tlsSession(peer, False)
    var original = tlsSession(server, False)
    tlsName(first, "localhost", False, "localhost")
    basicHandshake(original, first)
    _ = tlsRead(first, 1)
    check(tlsAuthorized(first) == strict, "initial trust")
    _ = tlsShutdown(first)
    transfer(first, original)
    _ = tlsShutdown(original)
    transfer(original, first)
    _ = tlsShutdown(first)
    var replacement = tlsContext(False, False, True, version, version)
    contextSystem(replacement)
    var client = tlsSession(replacement, False)
    tlsName(client, "localhost", False, "localhost")
    try:
        resume_from(client, first)
        raise Error("authority change accepted")
    except error:
        check(String(error).startswith("ERR_TLS_INVALID_STATE"), String(error))
    if strict:
        return
    # Exercise the post-handshake verification check independently of the context check.
    ref provider = peer.state[].library.tls()
    var session = provider.get_function[Int]("SSL_get1_session")
    var release = provider.get_function[NoneType]("SSL_SESSION_free")
    var set = provider.get_function[Int32]("SSL_set_session")
    var reused = provider.get_function[Int32]("SSL_session_reused")
    var current = session(first.state[].ssl)
    check(current != 0, "retained session")
    var installed = set(client.state[].ssl, current)
    release(current)
    check(installed == 1, "native session handoff")
    var second = tlsSession(server, False)
    try:
        basicHandshake(second, client)
        raise Error("lenient result admitted by strict client")
    except error:
        check(String(error).startswith("DEPTH_ZERO_SELF_SIGNED_CERT"), String(error))
    check(reused(client.state[].ssl) == 1, "expected native resumption")


def cut_after_flight(version: Int32, cut: Int) raises -> Bool:
    var server = tlsSession(context(True, version), False)
    var client = tlsSession(context(False, version), False)
    tlsName(client, "localhost", False, "localhost")
    var sent = 0
    for step in range(10):
        var current = client if step % 2 == 0 else server
        var other = server if step % 2 == 0 else client
        if current.state[].finished:
            return False
        var ready = tlsHandshake(current)
        var bytes = tlsTake(current)
        if not bytes:
            check(ready, "stalled on a flight")
            return False
        sent += 1
        if sent != cut:
            tlsFeed(other, Span(bytes))
            continue
        var eof = List[UInt8]()
        tlsFeed(current, Span(eof))
        try:
            if ready:
                _ = tlsRead(current, 1)
            else:
                _ = tlsHandshake(current)
            raise Error("missing transport EOF")
        except error:
            check(String(error).startswith("ECONNRESET:"), String(error))
        return True
    raise Error("unexpected handshake loop")


def flights(version: Int32) raises:
    var next = 1
    while cut_after_flight(version, next):
        next += 1
    check(next >= 4, "missing handshake flights")


def legacy() raises:
    var limited = tlsContext(True, False, True, 0x301, 0x302)
    credentials(limited, "cert.pem")
    try:
        _ = tlsSession(limited, False)
        raise Error("empty intersection at session creation")
    except problem:
        check(String(problem).startswith("ERR_TLS_INVALID_PROTOCOL_VERSION:"), String(problem))
    var client = tlsSession(context(False, 0x303), False)
    tlsName(client, "localhost", False, "localhost")
    var initial = tlsContext(True, False, True, 0x301, 0x303)
    check(initial.state[].policy.minimum == 0x303, "legacy lower bound")
    var server = tlsSession(initial, True)
    try:
        handshake(server, client, limited)
        raise Error("empty selection installed")
    except problem:
        check(String(problem).startswith("ERR_TLS_INVALID_PROTOCOL_VERSION:"), String(problem))
    check(server.state[].active is initial and len(tlsTake(server)) == 0, "session changed or sent a byte")
    var broken: List[UInt8] = [1, 2]
    try:
        contextPfx(initial, Span(broken), "")
        raise Error("malformed bundle accepted")
    except problem:
        check("not enough data" in String(problem), String(problem))


def cipher_groups() raises:
    var names = String("TLS_AES_128_GCM_SHA256")
    var cfg = tlsContext(True, False, True, 0x303, 0x303)
    contextAlgorithms(cfg, "", names, "", "")
    try:
        _ = tlsSession(cfg, False)
        raise Error("A modern suite was used with TLS 1.2")
    except error:
        check(String(error).startswith("ERR_TLS_INVALID_PROTOCOL_VERSION"), String(error))
    for index in range(2):
        var candidate = tlsContext(True, False, True, 0x303, 0x304)
        var older = String("DEFAULT" if index else "unknown")
        var newer = String("TLS_UNKNOWN") if index else names.copy()
        try:
            contextAlgorithms(candidate, older, newer, "", "")
            raise Error("A group with no match was accepted")
        except error:
            check(String(error).startswith("ERR_SSL_NO_CIPHER_MATCH"), String(error))


def keys() raises:
    var standalone = tlsContext(False, False, True, 0x303, 0x304)
    with open("key.pem", "r") as file:
        contextKey(standalone, file.read(), "")
    var mismatch = tlsContext(False, False, True, 0x303, 0x304)
    try:
        credentials(mismatch, "ca.pem")
        raise Error("mismatched key accepted")
    except problem:
        check(String(problem).startswith("ERR_OSSL_X509_KEY_VALUES_MISMATCH:"), String(problem))


def main() raises:
    keys()
    cipher_groups()
    legacy()
    bundles()
    for minor in range(3, 5):
        var version = Int32(0x300 + minor)
        flights(version)
        changedTrust(version, False)
        changedTrust(version, True)
        missingName(version)
        resume(version, "localhost")
        resume(version, "wrong.example")
        roundtrip(version)
        refused(version, "cert.pem", "", "localhost", "DEPTH_ZERO_SELF_SIGNED_CERT")
        refused(version, "cert.pem", "cert.pem", "wrong.example", "ERR_TLS_CERT_ALTNAME_INVALID")
        refused(version, "expired.pem", "expired.pem", "localhost", "CERT_HAS_EXPIRED")
        reconnect(version, False)
        reconnect(version, True)
        clientAuth(version, True)
        clientAuth(version, False)
        optional(version)
