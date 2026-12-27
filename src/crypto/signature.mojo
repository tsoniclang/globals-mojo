from .functions import sign_value, verify_value
from std.memory import ArcPointer
from .pkey import address, field_size, integer_bytes, from_bytes, require_pointer, encode_der, decode_der
from .material import require_success
from std.ffi import OwnedDLHandle
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..system.openssl import OpenSSL, clear_errors, take_error
from .handles import NativeCryptoKey
from .material import invalid
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_DigestSignInit_ex: Function[Int32]
    var EVP_DigestVerifyInit_ex: Function[Int32]
    var EVP_Q_mac: Function[Int]
    var CRYPTO_memcmp: Function[Int32]
    var ECDSA_SIG_free: Function[NoneType]
    var ECDSA_SIG_get0_r: Function[Int]
    var ECDSA_SIG_get0_s: Function[Int]
    var BN_clear_free: Function[NoneType]
    var ECDSA_SIG_set0: Function[Int32]
    var ECDSA_SIG_new: Function[Int]
    var EVP_PKEY_CTX_set_rsa_padding: Function[Int32]
    var EVP_PKEY_CTX_set_rsa_pss_saltlen: Function[Int32]
    var EVP_MD_CTX_new: Function[Int]
    var EVP_MD_CTX_free: Function[NoneType]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_DigestSignInit_ex = crypto.get_function[Int32]("EVP_DigestSignInit_ex")
        self.EVP_DigestVerifyInit_ex = crypto.get_function[Int32]("EVP_DigestVerifyInit_ex")
        self.EVP_Q_mac = crypto.get_function[Int]("EVP_Q_mac")
        self.CRYPTO_memcmp = crypto.get_function[Int32]("CRYPTO_memcmp")
        self.ECDSA_SIG_free = crypto.get_function[NoneType]("ECDSA_SIG_free")
        self.ECDSA_SIG_get0_r = crypto.get_function[Int]("ECDSA_SIG_get0_r")
        self.ECDSA_SIG_get0_s = crypto.get_function[Int]("ECDSA_SIG_get0_s")
        self.BN_clear_free = crypto.get_function[NoneType]("BN_clear_free")
        self.ECDSA_SIG_set0 = crypto.get_function[Int32]("ECDSA_SIG_set0")
        self.ECDSA_SIG_new = crypto.get_function[Int]("ECDSA_SIG_new")
        self.EVP_PKEY_CTX_set_rsa_padding = crypto.get_function[Int32]("EVP_PKEY_CTX_set_rsa_padding")
        self.EVP_PKEY_CTX_set_rsa_pss_saltlen = crypto.get_function[Int32]("EVP_PKEY_CTX_set_rsa_pss_saltlen")
        self.EVP_MD_CTX_new = crypto.get_function[Int]("EVP_MD_CTX_new")
        self.EVP_MD_CTX_free = crypto.get_function[NoneType]("EVP_MD_CTX_free")


def _load_api() raises -> _API:
    return _API()


def mac(lib: OwnedDLHandle, key: NativeCryptoKey, data: List[UInt8]) raises -> List[UInt8]:
    ref api = once["crypto_signature"](_load_api)[]
    var hmac = api.EVP_Q_mac
    var output = List[UInt8](length=64, fill=0)
    var size = UInt(0)
    var name = String("HMAC\0")
    var digest = key.key[].info.hash.value() + "\0"
    ref secret = key.key[].secret.value().data
    clear_errors(lib)
    # OpenSSL needs a byte address while the string is live.
    if hmac(Int(0), name.as_bytes().unsafe_ptr(), Int(0), digest.as_bytes().unsafe_ptr(), Int(0),
            secret.unsafe_ptr(), len(secret), data.unsafe_ptr(), len(data), output.unsafe_ptr(), len(output),
            Pointer(to=size)) == 0:
        _ = take_error(lib)
        raise invalid("HMAC failed")
    output.resize(Int(size), 0)
    return output^


@fieldwise_init
struct _SignMac(Work):
    comptime Result = List[UInt8]
    var key: NativeCryptoKey
    var data: List[UInt8]

    def run(deinit self) raises -> List[UInt8]:
        var ssl = OpenSSL()
        return mac(ssl.crypto(), self.key, self.data)


@fieldwise_init
struct _VerifyMac(Work):
    comptime Result = Bool
    var key: NativeCryptoKey
    var data: List[UInt8]
    var signature: List[UInt8]

    def run(deinit self) raises -> Bool:
        var ssl = OpenSSL()
        return self._verify(ssl.crypto())

    def _verify(self, lib: OwnedDLHandle) raises -> Bool:
        ref api = once["crypto_signature"](_load_api)[]
        var compare = api.CRYPTO_memcmp
        var expected = mac(lib, self.key, self.data)
        if len(expected) != len(self.signature):
            return False
        clear_errors(lib)
        # The native calls borrow addresses from live storage (expected, self.signature).
        return compare(expected.unsafe_ptr(), self.signature.unsafe_ptr(), len(expected)) == 0


def signMac(mut loop: Loop, key: NativeCryptoKey, var data: List[UInt8]) -> Pending[List[UInt8]]:
    return loop.work(_SignMac(key, data^))


def verifyMac(
    mut loop: Loop, key: NativeCryptoKey, var data: List[UInt8], var signature: List[UInt8]
) -> Pending[Bool]:
    return loop.work(_VerifyMac(key, data^, signature^))


def _fixed(lib: OwnedDLHandle, data: List[UInt8], width: Int) raises -> List[UInt8]:
    ref api = once["crypto_signature"](_load_api)[]
    var release = api.ECDSA_SIG_free
    var left = api.ECDSA_SIG_get0_r
    var right = api.ECDSA_SIG_get0_s
    var sig = decode_der["d2i_ECDSA_SIG"](lib, data)
    try:
        clear_errors(lib)
        var r = integer_bytes(lib, left(sig), width)
        clear_errors(lib)
        var s = integer_bytes(lib, right(sig), width)
        r.extend(s^)
        return r^
    finally:
        release(sig)


def _components(lib: OwnedDLHandle, sig: Int, bytes: List[UInt8], width: Int) raises:
    ref api = once["crypto_signature"](_load_api)[]
    var release = api.BN_clear_free
    var enter = api.ECDSA_SIG_set0
    var r = from_bytes(lib, bytes[:width])
    try:
        var s = from_bytes(lib, bytes[width:])
        try:
            clear_errors(lib)
            require_success(lib, enter(sig, r, s), "Invalid ECDSA signature")
        except error:
            release(s)
            raise error^
    except error:
        release(r)
        raise error^


def _der(lib: OwnedDLHandle, data: List[UInt8], width: Int) raises -> List[UInt8]:
    ref api = once["crypto_signature"](_load_api)[]
    var create = api.ECDSA_SIG_new
    var release = api.ECDSA_SIG_free
    clear_errors(lib)
    var sig = require_pointer(lib, create(), "Signature allocation")
    try:
        _components(lib, sig, data, width)
        return encode_der["i2d_ECDSA_SIG"](lib, sig)
    finally:
        release(sig)


@fieldwise_init
struct _Signing(Movable):
    var key: NativeCryptoKey
    var hash: String
    var salt: Int32

    def start(self, lib: OwnedDLHandle, ctx: Int, signing: Bool) raises:
        ref api = once["crypto_signature"](_load_api)[]
        var begin = api.EVP_DigestSignInit_ex if signing else api.EVP_DigestVerifyInit_ex
        var pk = 0
        var code: Int32
        clear_errors(lib)
        if self.hash:
            var name = self.hash.replace("-", "") + "\0"
            # OpenSSL needs the address of name for the call.
            code = begin(ctx, Pointer(to=pk), name.as_bytes().unsafe_ptr(), Int(0), Int(0), address(self.key), Int(0))
        else:
            code = begin(ctx, Pointer(to=pk), Int(0), Int(0), Int(0), address(self.key), Int(0))
        require_success(lib, code, "Signature initialization")
        if self.key.key[].info.name == "RSA-PSS":
            var set_padding = api.EVP_PKEY_CTX_set_rsa_padding
            var set_salt = api.EVP_PKEY_CTX_set_rsa_pss_saltlen
            clear_errors(lib)
            require_success(lib, set_padding(pk, Int32(6)), "PSS padding")
            clear_errors(lib)
            require_success(lib, set_salt(pk, self.salt), "PSS salt length")


@fieldwise_init
struct SigningInput(ImplicitlyCopyable, Identifiable):
    var settings: ArcPointer[_Signing]

    def __is__(self, other: Self) -> Bool:
        return self.settings is other.settings


def signing(key: NativeCryptoKey, hash: String, salt: Int32) -> SigningInput:
    return SigningInput(ArcPointer(_Signing(key, hash, salt)))


def _context(lib: OwnedDLHandle) raises -> Int:
    ref api = once["crypto_signature"](_load_api)[]
    var create = api.EVP_MD_CTX_new
    clear_errors(lib)
    return require_pointer(lib, create(), "Digest context")


@fieldwise_init
struct _Signer(Work):
    comptime Result = List[UInt8]
    var input: SigningInput
    var data: List[UInt8]

    def run(deinit self) raises -> List[UInt8]:
        var ssl = OpenSSL()
        return self._sign(ssl.crypto())

    def _sign(self, lib: OwnedDLHandle) raises -> List[UInt8]:
        ref api = once["crypto_signature"](_load_api)[]
        var close = api.EVP_MD_CTX_free
        var ctx = _context(lib)
        try:
            self.input.settings[].start(lib, ctx, True)
            var signature = sign_value(lib, ctx, Span(self.data))
            ref details = self.input.settings[].key.key[].info
            if details.name == "ECDSA":
                return _fixed(lib, signature, field_size(details))
            return signature^
        finally:
            close(ctx)


@fieldwise_init
struct _Verifier(Work):
    comptime Result = Bool
    var input: SigningInput
    var signature: List[UInt8]
    var data: List[UInt8]

    def run(deinit self) raises -> Bool:
        var ssl = OpenSSL()
        ref details = self.input.settings[].key.key[].info
        if details.name == "ECDSA":
            var width = field_size(details)
            if len(self.signature) != 2 * width:
                return False
            var der = _der(ssl.crypto(), self.signature, width)
            return self._verify(ssl.crypto(), der)
        return self._verify(ssl.crypto(), self.signature)

    def _verify(self, lib: OwnedDLHandle, signature: List[UInt8]) raises -> Bool:
        ref api = once["crypto_signature"](_load_api)[]
        var close = api.EVP_MD_CTX_free
        var ctx = _context(lib)
        try:
            self.input.settings[].start(lib, ctx, False)
            return verify_value(lib, ctx, Span(signature), Span(self.data))
        finally:
            close(ctx)


def sign(mut loop: Loop, input: SigningInput, var data: List[UInt8]) -> Pending[List[UInt8]]:
    return loop.work(_Signer(input, data^))


def verify(
    mut loop: Loop, input: SigningInput, var signature: List[UInt8], var data: List[UInt8]
) -> Pending[Bool]:
    return loop.work(_Verifier(input, signature^, data^))
