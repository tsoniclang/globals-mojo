from std.memory import ArcPointer
from .pkey import address, field_size, integer_bytes, from_bytes, require_pointer, encode_der, decode_der
from .material import require_success
from std.ffi import OwnedDLHandle
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..network.openssl import OpenSSL, clear_errors, take_error
from .handles import NativeCryptoKey
from .material import invalid


def mac(lib: OwnedDLHandle, key: NativeCryptoKey, data: List[UInt8]) raises -> List[UInt8]:
    var hmac = lib.get_function[Int]("EVP_Q_mac")
    var output = List[UInt8](length=64, fill=0)
    var size = UInt(0)
    var name = String("HMAC\0")
    var digest = key.key[].info.hash.value() + "\0"
    ref secret = key.key[].secret.value().data
    clear_errors(lib)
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
        var compare = lib.get_function[Int32]("CRYPTO_memcmp")
        var expected = mac(lib, self.key, self.data)
        if len(expected) != len(self.signature):
            return False
        clear_errors(lib)
        return compare(expected.unsafe_ptr(), self.signature.unsafe_ptr(), len(expected)) == 0


def signMac(mut loop: Loop, key: NativeCryptoKey, var data: List[UInt8]) -> Pending[List[UInt8]]:
    return loop.work(_SignMac(key, data^))


def verifyMac(
    mut loop: Loop, key: NativeCryptoKey, var data: List[UInt8], var signature: List[UInt8]
) -> Pending[Bool]:
    return loop.work(_VerifyMac(key, data^, signature^))


def _fixed(lib: OwnedDLHandle, data: List[UInt8], width: Int) raises -> List[UInt8]:
    var release = lib.get_function[NoneType]("ECDSA_SIG_free")
    var left = lib.get_function[Int]("ECDSA_SIG_get0_r")
    var right = lib.get_function[Int]("ECDSA_SIG_get0_s")
    var sig = decode_der(lib, "d2i_ECDSA_SIG", data)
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
    var release = lib.get_function[NoneType]("BN_clear_free")
    var enter = lib.get_function[Int32]("ECDSA_SIG_set0")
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
    var create = lib.get_function[Int]("ECDSA_SIG_new")
    var release = lib.get_function[NoneType]("ECDSA_SIG_free")
    clear_errors(lib)
    var sig = require_pointer(lib, create(), "Signature allocation")
    try:
        _components(lib, sig, data, width)
        return encode_der(lib, "i2d_ECDSA_SIG", sig)
    finally:
        release(sig)


@fieldwise_init
struct _Signing(Movable):
    var key: NativeCryptoKey
    var hash: String
    var salt: Int32

    def start(self, lib: OwnedDLHandle, ctx: Int, init: String) raises:
        var begin = lib.get_function[Int32](init)
        var pk = 0
        var code: Int32
        clear_errors(lib)
        if self.hash:
            var name = self.hash.replace("-", "") + "\0"
            code = begin(ctx, Pointer(to=pk), name.as_bytes().unsafe_ptr(), Int(0), Int(0), address(self.key), Int(0))
        else:
            code = begin(ctx, Pointer(to=pk), Int(0), Int(0), Int(0), address(self.key), Int(0))
        require_success(lib, code, "Signature initialization")
        if self.key.key[].info.name == "RSA-PSS":
            var set_padding = lib.get_function[Int32]("EVP_PKEY_CTX_set_rsa_padding")
            var set_salt = lib.get_function[Int32]("EVP_PKEY_CTX_set_rsa_pss_saltlen")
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
    var create = lib.get_function[Int]("EVP_MD_CTX_new")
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
        var close = lib.get_function[NoneType]("EVP_MD_CTX_free")
        var compute = lib.get_function[Int32]("EVP_DigestSign")
        var ctx = _context(lib)
        try:
            self.input.settings[].start(lib, ctx, "EVP_DigestSignInit_ex")
            var count = UInt(0)
            clear_errors(lib)
            var status = compute(ctx, Int(0), Pointer(to=count), self.data.unsafe_ptr(), len(self.data))
            require_success(lib, status, "Signature length")
            var signature = List[UInt8](length=Int(count), fill=0)
            clear_errors(lib)
            status = compute(ctx, signature.unsafe_ptr(), Pointer(to=count), self.data.unsafe_ptr(), len(self.data))
            require_success(lib, status, "Signing failed")
            signature.resize(Int(count), 0)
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
        var close = lib.get_function[NoneType]("EVP_MD_CTX_free")
        var check = lib.get_function[Int32]("EVP_DigestVerify")
        var ctx = _context(lib)
        try:
            self.input.settings[].start(lib, ctx, "EVP_DigestVerifyInit_ex")
            clear_errors(lib)
            var result = check(ctx, signature.unsafe_ptr(), len(signature), self.data.unsafe_ptr(), len(self.data))
            if result != 1:
                _ = take_error(lib)
            return result == 1
        finally:
            close(ctx)


def sign(mut loop: Loop, input: SigningInput, var data: List[UInt8]) -> Pending[List[UInt8]]:
    return loop.work(_Signer(input, data^))


def verify(
    mut loop: Loop, input: SigningInput, var signature: List[UInt8], var data: List[UInt8]
) -> Pending[Bool]:
    return loop.work(_Verifier(input, signature^, data^))
