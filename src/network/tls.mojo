from std.memory import ArcPointer
from .context import Control, Get, NativeContext, Release, _OPTIONS, validate_alpn
from ..system.openssl import OpenSSL, clear_errors, symbol, take_error
from .selection import Hello
from .socket import received
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle, ssl_handle


struct _API(Movable):
    var SSL_new: Function[Int]
    var BIO_free: Function[Int32]
    var BIO_s_mem: Function[Int]
    var BIO_new: Function[Int]
    var SSL_set_ex_data: Function[Int32]
    var SSL_set_accept_state: Function[NoneType]
    var SSL_set_connect_state: Function[NoneType]
    var SSL_set_alpn_protos: Function[Int32]
    var SSL_ctrl: Function[Int]
    var SSL_set_options: Function[UInt64]
    var SSL_set_verify: Function[NoneType]
    var SSL_CTX_get_client_CA_list: Function[Int]
    var SSL_dup_CA_list: Function[Int]
    var SSL_set_client_CA_list: Function[NoneType]
    var SSL_get0_param: Function[Int]
    var X509_VERIFY_PARAM_set1_ip_asc: Function[Int32]
    var X509_VERIFY_PARAM_set1_host: Function[Int32]
    var SSL_set_SSL_CTX: Function[Int]
    var SSL_get_session: Function[Int]
    var SSL_set_session: Function[Int32]
    var SSL_session_reused: Function[Int32]
    var X509_check_ip_asc: Function[Int32]
    var X509_check_host: Function[Int32]
    var SSL_get0_alpn_selected: Function[NoneType]
    var SSL_free: Release
    var SSL_do_handshake: _Call
    var SSL_shutdown: _Call
    var SSL_get_shutdown: _Call
    var SSL_has_pending: _Call
    var SSL_get_error: _Error
    var SSL_read_ex: _Transfer
    var SSL_write_ex: _Transfer
    var SSL_get_verify_result: Get
    var SSL_get0_peer_certificate: Get
    var BIO_read_ex: _Transfer
    var BIO_write_ex: _Transfer
    var BIO_ctrl_pending: Get
    var BIO_ctrl: Control
    var SSL_set_bio: def(Int, Int, Int) thin abi(.c) -> NoneType

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        ref ssl = ssl_handle()[]
        self.SSL_new = ssl.get_function[Int]("SSL_new")
        self.BIO_free = crypto.get_function[Int32]("BIO_free")
        self.BIO_s_mem = crypto.get_function[Int]("BIO_s_mem")
        self.BIO_new = crypto.get_function[Int]("BIO_new")
        self.SSL_set_ex_data = ssl.get_function[Int32]("SSL_set_ex_data")
        self.SSL_set_accept_state = ssl.get_function[NoneType]("SSL_set_accept_state")
        self.SSL_set_connect_state = ssl.get_function[NoneType]("SSL_set_connect_state")
        self.SSL_set_alpn_protos = ssl.get_function[Int32]("SSL_set_alpn_protos")
        self.SSL_ctrl = ssl.get_function[Int]("SSL_ctrl")
        self.SSL_set_options = ssl.get_function[UInt64]("SSL_set_options")
        self.SSL_set_verify = ssl.get_function[NoneType]("SSL_set_verify")
        self.SSL_CTX_get_client_CA_list = ssl.get_function[Int]("SSL_CTX_get_client_CA_list")
        self.SSL_dup_CA_list = ssl.get_function[Int]("SSL_dup_CA_list")
        self.SSL_set_client_CA_list = ssl.get_function[NoneType]("SSL_set_client_CA_list")
        self.SSL_get0_param = ssl.get_function[Int]("SSL_get0_param")
        self.X509_VERIFY_PARAM_set1_ip_asc = crypto.get_function[Int32]("X509_VERIFY_PARAM_set1_ip_asc")
        self.X509_VERIFY_PARAM_set1_host = crypto.get_function[Int32]("X509_VERIFY_PARAM_set1_host")
        self.SSL_set_SSL_CTX = ssl.get_function[Int]("SSL_set_SSL_CTX")
        self.SSL_get_session = ssl.get_function[Int]("SSL_get_session")
        self.SSL_set_session = ssl.get_function[Int32]("SSL_set_session")
        self.SSL_session_reused = ssl.get_function[Int32]("SSL_session_reused")
        self.X509_check_ip_asc = crypto.get_function[Int32]("X509_check_ip_asc")
        self.X509_check_host = crypto.get_function[Int32]("X509_check_host")
        self.SSL_get0_alpn_selected = ssl.get_function[NoneType]("SSL_get0_alpn_selected")
        self.SSL_free = symbol[Release](ssl, "SSL_free")
        self.SSL_do_handshake = symbol[_Call](ssl, "SSL_do_handshake")
        self.SSL_shutdown = symbol[_Call](ssl, "SSL_shutdown")
        self.SSL_get_shutdown = symbol[_Call](ssl, "SSL_get_shutdown")
        self.SSL_has_pending = symbol[_Call](ssl, "SSL_has_pending")
        self.SSL_get_error = symbol[_Error](ssl, "SSL_get_error")
        self.SSL_read_ex = symbol[_Transfer](ssl, "SSL_read_ex")
        self.SSL_write_ex = symbol[_Transfer](ssl, "SSL_write_ex")
        self.SSL_get_verify_result = symbol[Get](ssl, "SSL_get_verify_result")
        self.SSL_get0_peer_certificate = symbol[Get](ssl, "SSL_get0_peer_certificate")
        self.BIO_read_ex = symbol[_Transfer](crypto, "BIO_read_ex")
        self.BIO_write_ex = symbol[_Transfer](crypto, "BIO_write_ex")
        self.BIO_ctrl_pending = symbol[Get](crypto, "BIO_ctrl_pending")
        self.BIO_ctrl = symbol[Control](crypto, "BIO_ctrl")
        self.SSL_set_bio = symbol[def(Int, Int, Int) thin abi(.c) -> NoneType](ssl, "SSL_set_bio")


def _load_api() raises -> _API:
    return _API()

comptime _Call = def(Int) thin abi(.c) -> Int32
comptime _Error = def(Int, Int32) thin abi(.c) -> Int32
comptime _Count = Pointer[Int, MutUnsafeAnyOrigin]
comptime _Transfer = def(Int, Int, Int, _Count) thin abi(.c) -> Int32


def _identity(code: Int) -> String:
    if code == 9:
        return "CERT_NOT_YET_VALID"
    if code == 10:
        return "CERT_HAS_EXPIRED"
    if code == 18:
        return "DEPTH_ZERO_SELF_SIGNED_CERT"
    if code == 19:
        return "SELF_SIGNED_CERT_IN_CHAIN"
    if code == 20:
        return "UNABLE_TO_GET_ISSUER_CERT_LOCALLY"
    if code == 21:
        return "UNABLE_TO_VERIFY_LEAF_SIGNATURE"
    if code == 62 or code == 64:
        return "ERR_TLS_CERT_ALTNAME_INVALID"
    return String("ERR_TLS_CERTIFICATE_", code)


struct Session(Movable):
    var initial: NativeContext
    var active: NativeContext
    var hello: ArcPointer[Hello]
    var api: Pointer[_API, ImmUntrackedOrigin]
    var ssl: Int
    var input: Int
    var output: Int
    var status: Int32
    var identity: String
    var numeric: Bool
    var started: Bool
    var mismatch: Bool
    var finished: Bool
    var failed: Bool

    def __init__(out self, context: NativeContext, pause: Bool) raises:
        self.initial = context
        self.active = context
        self.hello = ArcPointer(Hello(pause, context.state[].names))
        self.api = once["network_tls"](_load_api)
        self.ssl = 0
        self.input = 0
        self.output = 0
        self.status = 0
        self.identity = ""
        self.numeric = False
        self.started = False
        self.mismatch = False
        self.finished = False
        self.failed = False

    def __deinit__(deinit self):
        self._close()

    def _close(self):
        if self.ssl:
            self.api[].SSL_free(self.ssl)

    def begin(mut self) raises:
        if self.failed:
            raise Error("ERR_TLS_INVALID_STATE: Failed TLS session")
        self.status = 0
        clear_errors(self.initial.state[].library.crypto())

    def application(mut self) raises:
        if not self.finished:
            raise Error("ERR_TLS_INVALID_STATE: TLS handshake incomplete")
        self.begin()

    def classify(mut self, result: Int32) raises:
        # This must be the very next OpenSSL call on this thread.
        self.status = self.api[].SSL_get_error(self.ssl, result)
        if self.status == 2 or self.status == 3 or self.status == 6 or self.status == 11:
            return
        self.failed = True
        var code = take_error(self.initial.state[].library.crypto())
        var verification = self.api[].SSL_get_verify_result(self.ssl)
        if verification and self.active.state[].policy.strict:
            raise Error(_identity(verification) + ": TLS peer verification failed")
        if (code & 0x7fffff) == 294 or self.status == 5:
            raise Error("ECONNRESET: Connection ended without close_notify")
        raise Error(String("ERR_TLS_PROTOCOL: OpenSSL error ", code))

    def create(mut self) raises:
        ref api = once["network_tls"](_load_api)[]
        self.begin()
        ref context = self.initial.state[]
        var active = context.for_session()
        var make = api.SSL_new
        self.ssl = make(active)
        context.check(self.ssl != 0, "SSL_new")
        var attach = api.SSL_set_bio
        var release = api.BIO_free
        var memory = api.BIO_s_mem
        var create = api.BIO_new
        var method = memory()
        self.input = create(method)
        if not self.input:
            raise Error("ERR_TLS_CONTEXT: SSL input BIO")
        self.output = create(method)
        if not self.output:
            _ = release(self.input)
            raise Error("ERR_TLS_CONTEXT: SSL output BIO")
        attach(self.ssl, self.input, self.output)
        if context.policy.server:
            var record = api.SSL_set_ex_data
            if record(self.ssl, Int32(0), Pointer(to=self.hello[])) != 1:
                raise Error("ERR_TLS_CONTEXT: SSL_set_ex_data")
            var accept = api.SSL_set_accept_state
            accept(self.ssl)
        else:
            var connect = api.SSL_set_connect_state
            connect(self.ssl)
            if context.names:
                var protocols = api.SSL_set_alpn_protos
                # OpenSSL needs the address of context.names for the call.
                if protocols(self.ssl, context.names.unsafe_ptr(), UInt32(len(context.names))) != 0:
                    raise Error("ERR_TLS_CONTEXT: ALPN")
        self.policy()

    def policy(mut self) raises:
        ref api = once["network_tls"](_load_api)[]
        ref context = self.active.state[]
        var control = api.SSL_ctrl
        var p = context.policy
        if control(self.ssl, Int32(123), Int(p.minimum), Int(0)) != 1 or \
                control(self.ssl, Int32(124), Int(p.maximum), Int(0)) != 1:
            raise Error("ERR_TLS_CONTEXT: Protocol versions")
        var options = api.SSL_set_options
        if (options(self.ssl, _OPTIONS) & _OPTIONS) != _OPTIONS:
            raise Error("ERR_TLS_CONTEXT: Protocol options")
        if control(self.ssl, Int32(106), Int(1), context.store(context.pointer)) != 1:
            raise Error("ERR_TLS_CONTEXT: Verification trust store")
        var verify = api.SSL_set_verify
        if p.server and p.request and not p.strict:
            verify(self.ssl, p.verify(), _record)
        else:
            verify(self.ssl, p.verify(), _strict)
        if p.server:
            var get = api.SSL_CTX_get_client_CA_list
            var copy = api.SSL_dup_CA_list
            var set = api.SSL_set_client_CA_list
            var list = get(context.pointer)
            var names = copy(list) if list else 0
            if list and not names:
                raise Error("ERR_TLS_CONTEXT: Copying client authority list")
            set(self.ssl, names)


def _strict(ok: Int32, store: Int) abi(.c) -> Int32:
    return ok


def _record(ok: Int32, store: Int) abi(.c) -> Int32:
    # In optional client-auth mode OpenSSL retains the verification result.
    return 1


@fieldwise_init
struct NativeSession(ImplicitlyCopyable, Identifiable):
    var state: ArcPointer[Session]

    def __is__(self, other: Self) -> Bool:
        return self.state is other.state


def tlsSession(context: NativeContext, pause: Bool) raises -> NativeSession:
    context.state[].policy.require_versions()
    var session = Session(context, pause)
    session.create()
    return NativeSession(ArcPointer(session^))


def tlsName(session: NativeSession, var identity: String, numeric: Bool, sni: String) raises:
    ref api = once["network_tls"](_load_api)[]
    if session.state[].started or session.state[].initial.state[].policy.server:
        raise Error("ERR_TLS_INVALID_STATE: Cannot set a TLS identity now")
    if not identity or "\0" in identity or "\0" in sni:
        raise Error("ERR_INVALID_ARG_VALUE: Invalid TLS name")
    ref state = session.state[]
    state.begin()
    var get = api.SSL_get0_param
    var parameters = get(state.ssl)
    if sni:
        var set = api.SSL_ctrl
        var name = sni + "\0"
        # The native calls borrow addresses from live storage (name, address, identity).
        if set(state.ssl, Int32(55), Int(0), name.as_bytes().unsafe_ptr()) != 1:
            raise Error("ERR_TLS_CONTEXT: SNI")
    if numeric:
        var ip = api.X509_VERIFY_PARAM_set1_ip_asc
        var address = identity + "\0"
        if ip(parameters, address.as_bytes().unsafe_ptr()) != 1:
            raise Error("ERR_TLS_CONTEXT: Invalid IP address")
    else:
        var host = api.X509_VERIFY_PARAM_set1_host
        if host(parameters, identity.as_bytes().unsafe_ptr(), identity.byte_length()) != 1:
            raise Error("ERR_TLS_CONTEXT: Invalid hostname")
    state.identity = identity^
    state.numeric = numeric


def tlsSelect(session: NativeSession, context: NativeContext, var protocols: List[UInt8], required: Bool) raises:
    ref api = once["network_tls"](_load_api)[]
    ref state = session.state[]
    if state.status != 11 or not context.state[].policy.server:
        raise Error("ERR_TLS_INVALID_STATE: No pending ClientHello")
    validate_alpn(protocols)
    state.begin()
    context.state[].policy.require_versions()
    var selected = context.state[].for_session()
    var select = api.SSL_set_SSL_CTX
    if select(state.ssl, selected) != selected:
        raise Error("ERR_TLS_CONTEXT: SSL_set_SSL_CTX")
    state.active = context
    state.policy()
    if required:
        state.hello[].protocols = protocols^
    state.hello[].require_match = required


def tlsOfferedName(session: NativeSession) -> String:
    return session.state[].hello[].name.copy()


def tlsOfferedProtocols(session: NativeSession) -> List[UInt8]:
    return session.state[].hello[].offered.copy()


def tlsReject(session: NativeSession):
    session.state[].hello[].rejected = True


def resume_from(session: NativeSession, previous: NativeSession) raises:
    ref api = once["network_tls"](_load_api)[]
    ref state = session.state[]
    ref old = previous.state[]
    if state.started or not old.finished or state.initial.state[].policy.server:
        raise Error("ERR_TLS_INVALID_STATE: Cannot resume session")
    if not (state.initial is old.initial):
        raise Error("ERR_TLS_INVALID_STATE: Session belongs to another client context")
    state.begin()
    var get = api.SSL_get_session
    var set = api.SSL_set_session
    var ticket = get(old.ssl)
    if not ticket or set(state.ssl, ticket) != 1:
        raise Error("ERR_TLS_INVALID_STATE: Session unavailable")


def _check_resumed(mut state: Session) raises:
    ref api = once["network_tls"](_load_api)[]
    ref context = state.initial.state[]
    var reused = api.SSL_session_reused
    if not reused(state.ssl):
        return
    var result = state.api[].SSL_get_verify_result(state.ssl)
    if result != 0 and context.policy.strict:
        state.failed = True
        raise Error(_identity(result) + ": The resumed peer did not pass verification")
    var peer = state.api[].SSL_get0_peer_certificate(state.ssl)
    if not peer:
        state.mismatch = True
    elif state.numeric:
        var ip = api.X509_check_ip_asc
        var address = state.identity + "\0"
        # The native calls borrow addresses from live storage (address, state.identity).
        state.mismatch = ip(peer, address.as_bytes().unsafe_ptr(), UInt32(0)) != 1
    else:
        var host = api.X509_check_host
        state.mismatch = host(peer, state.identity.as_bytes().unsafe_ptr(), state.identity.byte_length(),
                              UInt32(0), Int(0)) != 1
    if state.mismatch and context.policy.strict:
        state.failed = True
        raise Error("ERR_TLS_CERT_ALTNAME_INVALID: Resumed session has a different identity")


def tlsHandshake(session: NativeSession) raises -> Bool:
    ref state = session.state[]
    var policy = state.initial.state[].policy
    if not policy.server and policy.strict and not state.identity:
        raise Error("ERR_TLS_INVALID_STATE: A verified TLS client needs a peer identity")
    state.started = True
    state.begin()
    var result = state.api[].SSL_do_handshake(state.ssl)
    if result != 1:
        state.classify(result)
        return False
    if not policy.server:
        if state.identity:
            _check_resumed(state)
        else:
            state.mismatch = True
    state.finished = True
    return True


def tlsStatus(session: NativeSession) -> Int32:
    return session.state[].status


def tlsRead(session: NativeSession, size: UInt32) raises -> Optional[List[UInt8]]:
    ref state = session.state[]
    state.application()
    var limit = min(16384, Int(size))
    if limit == 0:
        raise Error("ERR_OUT_OF_RANGE: TLS read size must be positive")
    var data = List[UInt8](capacity=limit)
    # OpenSSL writes into reserved storage and only the filled bytes are read.
    data.resize(unsafe_uninit_length=limit)
    var read = 0
    var result = state.api[].SSL_read_ex(state.ssl, Int(data.unsafe_ptr()), limit,
                                Pointer(to=read))
    if result != 1:
        state.classify(result)
        if state.status != 6:
            return None
    return received(data, read)


def tlsWrite(session: NativeSession, data: Span[UInt8, _], offset: UInt32) raises -> UInt32:
    ref state = session.state[]
    state.application()
    if Int(offset) >= len(data):
        raise Error("ERR_OUT_OF_RANGE: Empty TLS write")
    var part = data[Int(offset):]
    var count = min(16384, len(part))
    var written = 0
    # OpenSSL needs the address of part for the call.
    var result = state.api[].SSL_write_ex(state.ssl, Int(part.unsafe_ptr()), count,
                                 Pointer(to=written))
    if result != 1:
        state.classify(result)
        return 0
    return UInt32(written)


def tlsTake(session: NativeSession) raises -> List[UInt8]:
    ref state = session.state[]
    var count = state.api[].BIO_ctrl_pending(state.output)
    var data = List[UInt8](capacity=count)
    if count:
        # OpenSSL writes into reserved storage and only the filled bytes are read.
        data.resize(unsafe_uninit_length=count)
        var got = 0
        if state.api[].BIO_read_ex(state.output, Int(data.unsafe_ptr()), count,
                          Pointer(to=got)) != 1 or got != count:
            raise Error("ERR_TLS_PROTOCOL: Cannot drain output BIO")
    return data^


def tlsFeed(session: NativeSession, bytes: Span[UInt8, _]) raises:
    ref state = session.state[]
    if not bytes:
        _ = state.api[].BIO_ctrl(state.input, 130, 0, 0)  # EOF after remaining bytes
        return
    var written = 0
    # OpenSSL needs the address of bytes for the call.
    if state.api[].BIO_write_ex(state.input, Int(bytes.unsafe_ptr()), len(bytes),
                      Pointer(to=written)) != 1 or written != len(bytes):
        raise Error("ERR_TLS_PROTOCOL: Cannot feed input BIO")


def tlsShutdown(session: NativeSession) raises -> Bool:
    ref state = session.state[]
    state.application()
    var result = state.api[].SSL_shutdown(state.ssl)
    if result == 0:
        state.status = 2
    elif result < 0:
        state.classify(result)
    return result == 1


def tlsIdle(session: NativeSession) -> Bool:
    ref state = session.state[]
    return (
        state.finished and not state.failed
        and not state.api[].SSL_get_shutdown(state.ssl)
        and not state.api[].SSL_has_pending(state.ssl)
        and not state.api[].BIO_ctrl_pending(state.input)
        and not state.api[].BIO_ctrl_pending(state.output)
    )


def tlsAuthorized(session: NativeSession) -> Bool:
    ref state = session.state[]
    return state.finished and not state.mismatch and state.api[].SSL_get0_peer_certificate(state.ssl) != 0 and state.api[].SSL_get_verify_result(state.ssl) == 0


def tlsAlpn(session: NativeSession) raises -> String:
    ref api = once["network_tls"](_load_api)[]
    ref state = session.state[]
    var get = api.SSL_get0_alpn_selected
    var address = 0
    var count = UInt32(0)
    get(state.ssl, Pointer(to=address), Pointer(to=count))
    if not count:
        return ""
    # OpenSSL supplies the selected protocol and length for this connection.
    var raw = Pointer[UInt8, ImmUnsafeAnyOrigin](unsafe_from_address=address)
    return String(from_utf8_lossy=Span[UInt8, ImmUnsafeAnyOrigin](unsafe_ptr=raw, length=Int(count)))
