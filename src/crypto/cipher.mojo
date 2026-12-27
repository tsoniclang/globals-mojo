from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..system.openssl import OpenSSL, clear_errors, take_error
from .handles import NativeCryptoKey
from .oaep import oaep
from .functions import IV_LENGTH, GET_TAG, SET_TAG, control, update, finish
from .material import Secret, invalid, require_success
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_CIPHER_CTX_new: Function[Int]
    var EVP_CIPHER_CTX_free: Function[NoneType]
    var OPENSSL_cleanse: Function[NoneType]
    var EVP_CIPHER_fetch: Function[Int]
    var EVP_CIPHER_free: Function[NoneType]
    var EVP_CipherInit_ex2: Function[Int32]
    var EVP_CIPHER_CTX_set_flags: Function[NoneType]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_CIPHER_CTX_new = crypto.get_function[Int]("EVP_CIPHER_CTX_new")
        self.EVP_CIPHER_CTX_free = crypto.get_function[NoneType]("EVP_CIPHER_CTX_free")
        self.OPENSSL_cleanse = crypto.get_function[NoneType]("OPENSSL_cleanse")
        self.EVP_CIPHER_fetch = crypto.get_function[Int]("EVP_CIPHER_fetch")
        self.EVP_CIPHER_free = crypto.get_function[NoneType]("EVP_CIPHER_free")
        self.EVP_CipherInit_ex2 = crypto.get_function[Int32]("EVP_CipherInit_ex2")
        self.EVP_CIPHER_CTX_set_flags = crypto.get_function[NoneType]("EVP_CIPHER_CTX_set_flags")


def _load_api() raises -> _API:
    return _API()


@fieldwise_init
struct Parameters(Movable):
    var mode: String
    var vector: List[UInt8]
    var extra: List[UInt8]
    var amount: Int


@fieldwise_init
struct NativeCipher(ImplicitlyCopyable, Identifiable):
    var spec: ArcPointer[Parameters]

    def __is__(self, other: Self) -> Bool:
        return self.spec is other.spec


def nativeCipher(mode: String, var vector: List[UInt8], var extra: List[UInt8], amount: Int32) -> NativeCipher:
    return NativeCipher(ArcPointer(Parameters(mode, vector^, extra^, Int(amount))))


# A partial-width counter may roll over once. Let EVP process each contiguous range.
def _split(vector: List[UInt8], bits: Int, size: Int) raises -> Int:
    var blocks = (size + 15) // 16
    if bits < 32 and blocks > 1 << bits:
        raise invalid("Input exceeds the counter range")
    var before_wrap = 1
    for i in range(bits):
        var mask = UInt8(1 << (i % 8))
        if (vector[15 - i // 8] & mask) == 0:
            if i >= 32:
                return size
            before_wrap += 1 << i
            if before_wrap >= blocks:
                return size
    return min(size, before_wrap * 16)


@fieldwise_init
struct _Cipher(Work):
    comptime Result = List[UInt8]
    var options: NativeCipher
    var key: NativeCryptoKey
    var input: Secret
    var encrypt: Bool

    def run(deinit self) raises -> List[UInt8]:
        var owner = OpenSSL()
        try:
            return self._process(owner.crypto())
        except error:
            if not self.encrypt:
                raise invalid("Decryption failed")
            raise error^

    def _process(self, lib: OwnedDLHandle) raises -> List[UInt8]:
        ref api = once["crypto_cipher"](_load_api)[]
        if self.options.spec[].mode == "RSA-OAEP":
            return oaep(lib, self.key, self.options.spec[].extra, self.input.data, self.encrypt)
        var create = api.EVP_CIPHER_CTX_new
        var free = api.EVP_CIPHER_CTX_free
        var wipe = api.OPENSSL_cleanse
        var bytes = List[UInt8](length=len(self.input.data) + 32, fill=0)
        clear_errors(lib)
        var ctx = create()
        if ctx == 0:
            _ = take_error(lib)
            raise invalid("Cipher allocation")
        try:
            self._start(lib, ctx)
            var size = self._transform(lib, ctx, bytes)
            bytes.resize(size, 0)
            return bytes^
        except err:
            # OpenSSL needs the address of bytes for the call.
            wipe(bytes.unsafe_ptr(), len(bytes))
            raise err^
        finally:
            free(ctx)

    def _start(self, lib: OwnedDLHandle, ctx: Int) raises:
        ref api = once["crypto_cipher"](_load_api)[]
        ref spec = self.options.spec[]
        var find = api.EVP_CIPHER_fetch
        var free = api.EVP_CIPHER_free
        var init = api.EVP_CipherInit_ex2
        var mode = String("WRAP") if spec.mode == "AES-KW" else String(spec.mode[byte=4:])
        var name = String("AES-", len(self.key.key[].secret.value().data) * 8, "-", mode, "\0")
        clear_errors(lib)
        # The native calls borrow addresses from live storage (name, spec.vector, .data).
        var algorithm = find(Int(0), name.as_bytes().unsafe_ptr(), Int(0))
        if not algorithm:
            _ = take_error(lib)
            raise invalid("Unsupported cipher")
        try:
            if spec.mode == "AES-KW":
                var flags = api.EVP_CIPHER_CTX_set_flags
                clear_errors(lib)
                flags(ctx, Int32(1))
            clear_errors(lib)
            var code = init(ctx, algorithm, Int(0), Int(0), Int32(self.encrypt), Int(0))
            require_success(lib, code, "Cipher initialization")
            if spec.mode == "AES-GCM":
                control(lib, ctx, IV_LENGTH, len(spec.vector), 0)
            var vector = Int(spec.vector.unsafe_ptr()) if len(spec.vector) else 0
            clear_errors(lib)
            code = init(ctx, Int(0), self.key.key[].secret.value().data.unsafe_ptr(), vector, Int32(self.encrypt), Int(0))
            require_success(lib, code, "Cipher key")
        finally:
            free(algorithm)

    def _transform(self, lib: OwnedDLHandle, ctx: Int, mut result: List[UInt8]) raises -> Int:
        ref spec = self.options.spec[]
        # The native calls borrow addresses from live storage (result, self.input.data).
        var at = Int(result.unsafe_ptr())
        var end = len(self.input.data)
        var tag = 0
        if spec.mode == "AES-GCM":
            tag = spec.amount // 8
            if not self.encrypt:
                end -= tag
                if end < 0:
                    raise invalid("Decryption failed")
                control(lib, ctx, SET_TAG, tag, Int(self.input.data.unsafe_ptr()) + end)
            _ = update(lib, ctx, 0, Span(spec.extra))
        if spec.mode == "AES-KW" and (end % 8 != 0 or end < (16 if self.encrypt else 24)):
            raise invalid("Invalid wrapped size")
        var split = _split(spec.vector, spec.amount, end) if spec.mode == "AES-CTR" else end
        var used = update(lib, ctx, at, Span(self.input.data)[:split])
        if split < end:
            self._restart(lib, ctx)
            used += update(lib, ctx, at + used, Span(self.input.data)[split:end])
        used += finish(lib, ctx, at + used)
        if self.encrypt and tag:
            control(lib, ctx, GET_TAG, tag, at + used)
            used += tag
        return used

    def _restart(self, lib: OwnedDLHandle, ctx: Int) raises:
        ref api = once["crypto_cipher"](_load_api)[]
        ref spec = self.options.spec[]
        var vector = spec.vector.copy()
        for i in range(spec.amount):
            vector[15 - i // 8] &= ~UInt8(1 << (i % 8))
        var init = api.EVP_CipherInit_ex2
        clear_errors(lib)
        # EVP_CipherInit_ex2 needs the address of vector for the call.
        var code = init(ctx, Int(0), Int(0), vector.unsafe_ptr(), Int32(self.encrypt), Int(0))
        require_success(lib, code, "Cipher counter reset")


def cipherBytes(
    mut loop: Loop, options: NativeCipher, key: NativeCryptoKey, var data: List[UInt8], encrypt: Bool
) raises -> Pending[List[UInt8]]:
    return loop.work(_Cipher(options, key, Secret(data^), encrypt))
