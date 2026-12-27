from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from ..system.openssl import OpenSSL, clear_errors, symbol, take_error
from .selection import Hooks, install
from ..text.cstring import copied
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle, ssl_handle


struct _API(Movable):
    var TLS_method: Function[Int]
    var SSL_CTX_new: Function[Int]
    var ERR_reason_error_string: Function[Int]
    var i2d_X509: Function[Int32]
    var SHA256: Function[Int]
    var SSL_CTX_set_session_id_context: Function[Int32]
    var SSL_CTX_set_options: Function[UInt64]
    var SSL_CTX_set_default_verify_paths: Function[Int32]
    var BIO_new_mem_buf: Function[Int]
    var X509_STORE_add_cert: Function[Int32]
    var SSL_CTX_add_client_CA: Function[Int32]
    var SSL_CTX_use_certificate: Function[Int32]
    var SSL_CTX_get0_certificate: Function[Int]
    var SSL_CTX_use_PrivateKey: Function[Int32]
    var SSL_CTX_check_private_key: Function[Int32]
    var PEM_read_bio_PrivateKey: Function[Int]
    var d2i_PKCS12_bio: Function[Int]
    var PKCS12_parse: Function[Int32]
    var SSL_CTX_set_ciphersuites: Function[Int32]
    var SSL_CTX_set_cipher_list: Function[Int32]
    var SSL_CTX_free: Release
    var SSL_CTX_ctrl: Control
    var SSL_CTX_get_cert_store: Get
    var BIO_free: def(Int) thin abi(.c) -> Int32
    var X509_free: Release
    var PEM_read_bio_X509_AUX: def(Int, Int, Int, Int) thin abi(.c) -> Int
    var EVP_PKEY_free: Release
    var OPENSSL_sk_shift: Get
    var PKCS12_free: Release
    var OPENSSL_sk_pop_free: def(Int, Release) thin abi(.c) -> NoneType

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        ref ssl = ssl_handle()[]
        self.TLS_method = ssl.get_function[Int]("TLS_method")
        self.SSL_CTX_new = ssl.get_function[Int]("SSL_CTX_new")
        self.ERR_reason_error_string = crypto.get_function[Int]("ERR_reason_error_string")
        self.i2d_X509 = crypto.get_function[Int32]("i2d_X509")
        self.SHA256 = crypto.get_function[Int]("SHA256")
        self.SSL_CTX_set_session_id_context = ssl.get_function[Int32]("SSL_CTX_set_session_id_context")
        self.SSL_CTX_set_options = ssl.get_function[UInt64]("SSL_CTX_set_options")
        self.SSL_CTX_set_default_verify_paths = ssl.get_function[Int32]("SSL_CTX_set_default_verify_paths")
        self.BIO_new_mem_buf = crypto.get_function[Int]("BIO_new_mem_buf")
        self.X509_STORE_add_cert = crypto.get_function[Int32]("X509_STORE_add_cert")
        self.SSL_CTX_add_client_CA = ssl.get_function[Int32]("SSL_CTX_add_client_CA")
        self.SSL_CTX_use_certificate = ssl.get_function[Int32]("SSL_CTX_use_certificate")
        self.SSL_CTX_get0_certificate = ssl.get_function[Int]("SSL_CTX_get0_certificate")
        self.SSL_CTX_use_PrivateKey = ssl.get_function[Int32]("SSL_CTX_use_PrivateKey")
        self.SSL_CTX_check_private_key = ssl.get_function[Int32]("SSL_CTX_check_private_key")
        self.PEM_read_bio_PrivateKey = crypto.get_function[Int]("PEM_read_bio_PrivateKey")
        self.d2i_PKCS12_bio = crypto.get_function[Int]("d2i_PKCS12_bio")
        self.PKCS12_parse = crypto.get_function[Int32]("PKCS12_parse")
        self.SSL_CTX_set_ciphersuites = ssl.get_function[Int32]("SSL_CTX_set_ciphersuites")
        self.SSL_CTX_set_cipher_list = ssl.get_function[Int32]("SSL_CTX_set_cipher_list")
        self.SSL_CTX_free = symbol[Release](ssl, "SSL_CTX_free")
        self.SSL_CTX_ctrl = symbol[Control](ssl, "SSL_CTX_ctrl")
        self.SSL_CTX_get_cert_store = symbol[Get](ssl, "SSL_CTX_get_cert_store")
        self.BIO_free = symbol[def(Int) thin abi(.c) -> Int32](crypto, "BIO_free")
        self.X509_free = symbol[Release](crypto, "X509_free")
        self.PEM_read_bio_X509_AUX = symbol[def(Int, Int, Int, Int) thin abi(.c) -> Int](crypto, "PEM_read_bio_X509_AUX")
        self.EVP_PKEY_free = symbol[Release](crypto, "EVP_PKEY_free")
        self.OPENSSL_sk_shift = symbol[Get](crypto, "OPENSSL_sk_shift")
        self.PKCS12_free = symbol[Release](crypto, "PKCS12_free")
        self.OPENSSL_sk_pop_free = symbol[def(Int, Release) thin abi(.c) -> NoneType](crypto, "OPENSSL_sk_pop_free")


def _load_api() raises -> _API:
    return _API()

comptime Release = def(Int) thin abi(.c) -> NoneType
comptime Get = def(Int) thin abi(.c) -> Int
comptime Control = def(Int, Int32, Int, Int) thin abi(.c) -> Int
comptime _OPTIONS = UInt64(1 << 17 | 1 << 30)  # NO_COMPRESSION | NO_RENEGOTIATION
comptime _TLS12 = Int32(0x303)
comptime _TLS13 = Int32(0x304)


@fieldwise_init
struct Policy(ImplicitlyCopyable):
    var server: Bool
    var request: Bool
    var strict: Bool
    var minimum: Int32
    var maximum: Int32

    def require_versions(self) raises:
        if self.maximum < self.minimum:
            raise Error("ERR_TLS_INVALID_PROTOCOL_VERSION: Require TLS 1.2 or TLS 1.3")

    def verify(self) -> Int32:
        if self.server:
            if not self.request:
                return 0
            return Int32(3 if self.strict else 1)
        return Int32(1 if self.strict else 0)


def _no_start_line(code: UInt64) -> Bool:
    return code >> 23 == 9 and (code & 0x7fffff) == 108


# These calls run only while the session or its context still owns both libraries.
struct Context(Movable):
    var library: OpenSSL
    var free: Release
    var control: Control
    var store: Get
    var pointer: Int
    var policy: Policy
    var names: List[UInt8]
    var session_policy: List[UInt8]
    var hooks: Optional[ArcPointer[Hooks]]

    def __init__(out self, policy: Policy) raises:
        ref api = once["network_context"](_load_api)[]
        self.library = OpenSSL()
        self.policy = policy
        self.names = List[UInt8]()
        self.session_policy = List[UInt8]()
        if policy.server:
            self.session_policy.append(UInt8(1 if policy.request else 0))
            self.session_policy.append(UInt8(1 if policy.strict else 0))
        self.hooks = None
        clear_errors(self.library.crypto())
        self.free = api.SSL_CTX_free
        self.control = api.SSL_CTX_ctrl
        self.store = api.SSL_CTX_get_cert_store
        var method = api.TLS_method
        var create = api.SSL_CTX_new
        self.pointer = create(method())
        if not self.pointer:
            raise Error("ERR_TLS_CONTEXT: SSL_CTX_new")

    def __deinit__(deinit self):
        self._release()

    def _release(self):
        if self.pointer:
            self.free(self.pointer)

    def check(mut self, ok: Bool, name: StaticString) raises:
        ref api = once["network_context"](_load_api)[]
        if not ok:
            var code = take_error(self.library.crypto())
            if code >> 23 == 20 and (code & 0x7fffff) == 185:  # SSL_R_NO_CIPHER_MATCH
                raise Error("ERR_SSL_NO_CIPHER_MATCH: No cipher match")
            if code >> 23 == 11 and (code & 0x7fffff) == 116:
                raise Error("ERR_OSSL_X509_KEY_VALUES_MISMATCH: Key values mismatch")
            if _no_start_line(code):
                raise Error("ERR_OSSL_PEM_NO_START_LINE: Invalid PEM text")
            var reason = api.ERR_reason_error_string
            var text = reason(code)
            if text:
                raise Error(String("ERR_TLS_CONTEXT: ", name, ": ", copied(text)))
            raise Error(String("ERR_TLS_CONTEXT: ", name, " (", code, ")"))

    def add_authority(mut self, cert: Int) raises:
        ref api = once["network_context"](_load_api)[]
        if not self.session_policy:
            raise Error("ERR_TLS_INVALID_STATE: Server context already in use")
        var encode = api.i2d_X509
        var count = Int(encode(cert, Int(0)))
        if count <= 0:
            self.check(False, "i2d_X509")
            return
        var offset = len(self.session_policy)
        self.session_policy.resize(offset + count, 0)
        # The policy buffer reserves space for the next authority digest.
        var output = self.session_policy.unsafe_ptr().unsafe_offset(offset)
        var size = encode(cert, Pointer(to=output))
        self.check(Int(size) == count, "i2d_X509")

    def for_session(mut self) raises -> Int:
        ref api = once["network_context"](_load_api)[]
        # Both SSL_new and SSL_set_SSL_CTX inherit the context id before lookup.
        if self.session_policy:
            var hash = api.SHA256
            var id = Array[UInt8, 32](fill=0)
            # The native calls borrow addresses from live storage (self.session_policy, id).
            var done = hash(self.session_policy.unsafe_ptr(), UInt(len(self.session_policy)), id.unsafe_ptr())
            self.check(done != 0, "SHA256")
            var set = api.SSL_CTX_set_session_id_context
            var ok = set(self.pointer, id.unsafe_ptr(), UInt32(len(id)))
            self.check(ok == 1, "SSL_CTX_set_session_id_context")
            self.session_policy = List[UInt8]()
        return self.pointer

    def setup(mut self) raises:
        ref api = once["network_context"](_load_api)[]
        self.check(self.control(self.pointer, 123, Int(self.policy.minimum), 0) == 1, "minVersion")
        self.check(self.control(self.pointer, 124, Int(self.policy.maximum), 0) == 1, "maxVersion")
        _ = self.control(self.pointer, 33, 2, 0)  # SSL_MODE_ACCEPT_MOVING_WRITE_BUFFER
        var options = api.SSL_CTX_set_options
        var flags = options(self.pointer, _OPTIONS)
        self.check((flags & _OPTIONS) == _OPTIONS, "SSL_CTX_set_options")
        if self.policy.server:
            self.hooks = install(self.library.tls(), self.pointer)


@fieldwise_init
struct NativeContext(ImplicitlyCopyable, Identifiable):
    var state: ArcPointer[Context]

    def __is__(self, other: Self) -> Bool:
        return self.state is other.state


def tlsContext(
    server: Bool, request: Bool, strict: Bool, minimum: Int32, maximum: Int32
) raises -> NativeContext:
    if minimum < 0x301 or minimum > _TLS13 or maximum < 0x301 or maximum > _TLS13:
        raise Error("ERR_TLS_INVALID_PROTOCOL_VERSION: Unrecognized TLS version")
    var context = Context(Policy(server, request, strict, max(_TLS12, minimum), maximum))
    context.setup()
    return NativeContext(ArcPointer(context^))


def contextSystem(context: NativeContext) raises:
    ref api = once["network_context"](_load_api)[]
    ref state = context.state[]
    clear_errors(state.library.crypto())
    var defaults = api.SSL_CTX_set_default_verify_paths
    var ok = defaults(state.pointer)
    state.check(ok == 1, "SSL_CTX_set_default_verify_paths")


def validate_alpn(names: List[UInt8]) raises:
    var at = 0
    while at < len(names):
        var size = Int(names[at])
        if size == 0 or size > len(names) - at - 1:
            raise Error("ERR_INVALID_ARG_VALUE: Invalid ALPN list")
        at += size + 1
    if at > 65535:
        raise Error("ERR_OUT_OF_RANGE: ALPN list")


def contextAlpn(context: NativeContext, var names: List[UInt8]) raises:
    validate_alpn(names)
    context.state[].names = names^


def _input(lib: OwnedDLHandle, bytes: Span[UInt8, _]) raises -> Int:
    ref api = once["network_context"](_load_api)[]
    if len(bytes) == 0:
        raise Error("ERR_OSSL_PEM_NO_START_LINE: Empty credential")
    if len(bytes) > 2147483647:
        raise Error("ERR_OUT_OF_RANGE: TLS credential size")
    var create = api.BIO_new_mem_buf
    # BIO_new_mem_buf needs the address of bytes for the call.
    var bio = create(bytes.unsafe_ptr(), Int32(len(bytes)))
    if not bio:
        raise Error("ERR_TLS_CONTEXT: BIO_new_mem_buf")
    return bio


# An added chain certificate transfers to SSL_CTX. The leaf and trust store
# take their own reference, so the local reference is always released.
def _certificate(mut state: Context, cert: Int, authority: Bool, leaf: Bool) raises -> Bool:
    ref api = once["network_context"](_load_api)[]
    if authority:
        if state.policy.server:
            state.add_authority(cert)
        var add = api.X509_STORE_add_cert
        var ok = add(state.store(state.pointer), cert)
        state.check(ok == 1, "X509_STORE_add_cert")
        if state.policy.server:
            var client = api.SSL_CTX_add_client_CA
            var added = client(state.pointer, cert)
            state.check(added == 1, "SSL_CTX_add_client_CA")
        return False
    if leaf:
        var use = api.SSL_CTX_use_certificate
        var ok = use(state.pointer, cert)
        state.check(ok == 1, "SSL_CTX_use_certificate")
        return False
    state.check(state.control(state.pointer, 14, 0, cert) == 1, "SSL_CTX_add_extra_chain_cert")
    return True


def contextCertificates(context: NativeContext, text: String, authority: Bool) raises:
    ref api = once["network_context"](_load_api)[]
    ref state = context.state[]
    ref lib = state.library.crypto()
    var drop_bio = api.BIO_free
    var drop_cert = api.X509_free
    var read = api.PEM_read_bio_X509_AUX
    clear_errors(lib)
    var bio = _input(lib, text.as_bytes())
    try:
        var first = True
        while True:
            var cert = read(bio, 0, 0, 0)
            if not cert:
                var code = take_error(state.library.crypto())
                if not first and _no_start_line(code):
                    return
                if _no_start_line(code):
                    raise Error("ERR_OSSL_PEM_NO_START_LINE: Invalid certificate")
                raise Error(String("ERR_TLS_CERTIFICATE: PEM read failed (", code, ")"))
            var transferred = False
            try:
                transferred = _certificate(state, cert, authority, first)
            finally:
                if not transferred:
                    drop_cert(cert)
            first = False
    finally:
        _ = drop_bio(bio)


def _use_key(mut state: Context, key: Int) raises:
    ref api = once["network_context"](_load_api)[]
    var leaf = api.SSL_CTX_get0_certificate
    var supplied = leaf(state.pointer) != 0
    var use = api.SSL_CTX_use_PrivateKey
    var ok = use(state.pointer, key)
    state.check(ok == 1, "SSL_CTX_use_PrivateKey")
    if not supplied:
        return
    var check = api.SSL_CTX_check_private_key
    var valid = check(state.pointer)
    state.check(valid == 1, "SSL_CTX_check_private_key")


def _passphrase(text: String) raises -> String:
    if "\0" in text:
        raise Error("ERR_INVALID_ARG_VALUE: NUL in passphrase")
    return text + "\0"


def contextKey(context: NativeContext, text: String, passphrase: String) raises:
    ref api = once["network_context"](_load_api)[]
    ref state = context.state[]
    var password = _passphrase(passphrase)
    ref lib = state.library.crypto()
    var drop = api.EVP_PKEY_free
    var drop_bio = api.BIO_free
    var read = api.PEM_read_bio_PrivateKey
    clear_errors(lib)
    var bio = _input(lib, text.as_bytes())
    try:
        # PEM_read_bio_PrivateKey needs the address of password for the call.
        var key = read(bio, Int(0), Int(0), password.as_bytes().unsafe_ptr())
        state.check(key != 0, "PEM_read_bio_PrivateKey")
        try:
            _use_key(state, key)
        finally:
            drop(key)
    finally:
        _ = drop_bio(bio)


def contextTickets(context: NativeContext) raises -> List[UInt8]:
    ref state = context.state[]
    clear_errors(state.library.crypto())
    var length = state.control(state.pointer, 58, 0, 0)
    state.check(length > 0, "ticket size")
    var bytes = List[UInt8](length=length, fill=0)
    # OpenSSL needs the address of bytes for the call.
    var ok = state.control(state.pointer, 58, length, Int(bytes.unsafe_ptr()))
    state.check(ok == 1, "ticket keys")
    return bytes^


def setContextTickets(context: NativeContext, bytes: Span[UInt8, _]) raises:
    ref state = context.state[]
    clear_errors(state.library.crypto())
    var length = state.control(state.pointer, 58, 0, 0)
    state.check(length > 0, "ticket size")
    if len(bytes) != length:
        raise Error(String("ERR_INVALID_ARG_VALUE: Expected ", length, " bytes for ticket keys"))
    # OpenSSL needs the address of bytes for the call.
    var ok = state.control(state.pointer, 59, length, Int(bytes.unsafe_ptr()))
    state.check(ok == 1, "ticket keys")


@fieldwise_init
struct _Bundle(Movable):
    var key: Int
    var cert: Int
    var chain: Int


def _install(mut state: Context, bundle: _Bundle) raises:
    ref api = once["network_context"](_load_api)[]
    if bundle.cert:
        _ = _certificate(state, bundle.cert, False, True)
    if bundle.key:
        _use_key(state, bundle.key)
    if bundle.chain:
        var pop = api.OPENSSL_sk_shift
        var drop = api.X509_free
        var cert = pop(bundle.chain)
        while cert:
            try:
                _ = _certificate(state, cert, False, False)
            except error:
                drop(cert)
                raise error^
            cert = pop(bundle.chain)


def contextPfx(context: NativeContext, data: Span[UInt8, _], passphrase: String) raises:
    ref api = once["network_context"](_load_api)[]
    ref state = context.state[]
    var password = _passphrase(passphrase)
    ref crypto = state.library.crypto()
    var drop = api.PKCS12_free
    var drop_key = api.EVP_PKEY_free
    var drop_cert = api.X509_free
    var drop_bio = api.BIO_free
    var drop_chain = api.OPENSSL_sk_pop_free
    var read = api.d2i_PKCS12_bio
    var parse = api.PKCS12_parse
    clear_errors(crypto)
    var bio = _input(crypto, data)
    var container = read(bio, Int(0))
    _ = drop_bio(bio)
    if not container:
        state.check(False, "d2i_PKCS12_bio")
        return
    var bundle = _Bundle(0, 0, 0)
    # OpenSSL needs the address of password for the call.
    var status = parse(container, password.as_bytes().unsafe_ptr(), Pointer(to=bundle.key),
                       Pointer(to=bundle.cert), Pointer(to=bundle.chain))
    drop(container)
    try:
        state.check(status == 1, "PKCS12_parse")
        _install(state, bundle)
    finally:
        if bundle.chain:
            drop_chain(bundle.chain, drop_cert)
        if bundle.key:
            drop_key(bundle.key)
        if bundle.cert:
            drop_cert(bundle.cert)


def _terminated(value: String) raises -> String:
    if "\0" in value:
        raise Error("ERR_INVALID_ARG_VALUE: NUL in TLS configuration")
    return value + "\0"


def _configure(mut state: Context, key: Int32, list: String) raises:
    # OpenSSL needs the address of list for the call.
    var ok = state.control(state.pointer, key, 0, Int(list.as_bytes().unsafe_ptr()))
    state.check(ok == 1, "TLS algorithm list")


def configure_suites(mut state: Context, suites: String) raises:
    ref api = once["network_context"](_load_api)[]
    var names = _terminated(suites)
    var select = api.SSL_CTX_set_ciphersuites
    # SSL_CTX_set_ciphersuites needs the address of names for the call.
    var ok = select(state.pointer, names.as_bytes().unsafe_ptr())
    state.check(ok == 1, "SSL_CTX_set_ciphersuites")


def contextAlgorithms(
    context: NativeContext, ciphers: String, suites: String, sigalgs: String, groups: String
) raises:
    ref api = once["network_context"](_load_api)[]
    ref state = context.state[]
    clear_errors(state.library.crypto())
    if suites:
        configure_suites(state, suites)
        if not ciphers:
            state.policy.minimum = _TLS13
            state.check(state.control(state.pointer, 123, Int(_TLS13), 0) == 1, "minVersion")
    if ciphers:
        var list = _terminated(ciphers)
        var set = api.SSL_CTX_set_cipher_list
        # SSL_CTX_set_cipher_list needs the address of list for the call.
        var ok = set(state.pointer, list.as_bytes().unsafe_ptr())
        state.check(ok == 1, "ciphers")
    if sigalgs:
        _configure(state, 98, _terminated(sigalgs))
    if groups and groups != "auto":
        _configure(state, 92, _terminated(groups))
