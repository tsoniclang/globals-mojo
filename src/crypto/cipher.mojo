from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..network.openssl import OpenSSL, clear_errors, take_error
from .handles import NativeCryptoKey
from .oaep import oaep
from .material import Secret, invalid, require_success


comptime _IV_LENGTH = Int32(0x09)
comptime _GET_TAG = Int32(0x10)
comptime _SET_TAG = Int32(0x11)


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


def _control(lib: OwnedDLHandle, ctx: Int, op: Int32, amount: Int, at: Int) raises:
    var control = lib.get_function[Int32]("EVP_CIPHER_CTX_ctrl")
    clear_errors(lib)
    require_success(lib, control(ctx, op, Int32(amount), at), "Cipher parameters")


def _update(lib: OwnedDLHandle, ctx: Int, output: Int, data: Span[UInt8, _]) raises -> Int:
    var update = lib.get_function[Int32]("EVP_CipherUpdate")
    var count = 0
    var pos = 0
    while pos < len(data):
        var size = Int32(min(1 << 30, len(data) - pos))
        var written = Int32(0)
        var to = 0 if output == 0 else output + count
        clear_errors(lib)
        var status = update(ctx, to, Pointer(to=written), data.unsafe_ptr().unsafe_offset(pos), size)
        require_success(lib, status, "Cipher update")
        count += Int(written)
        pos += Int(size)
    return count


def _finish(lib: OwnedDLHandle, ctx: Int, to: Int) raises -> Int:
    var finish = lib.get_function[Int32]("EVP_CipherFinal_ex")
    var written = Int32(0)
    clear_errors(lib)
    require_success(lib, finish(ctx, to, Pointer(to=written)), "Cipher finish")
    return Int(written)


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
        if self.options.spec[].mode == "RSA-OAEP":
            return oaep(lib, self.key, self.options.spec[].extra, self.input.data, self.encrypt)
        var create = lib.get_function[Int]("EVP_CIPHER_CTX_new")
        var free = lib.get_function[NoneType]("EVP_CIPHER_CTX_free")
        var wipe = lib.get_function[NoneType]("OPENSSL_cleanse")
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
            wipe(bytes.unsafe_ptr(), len(bytes))
            raise err^
        finally:
            free(ctx)

    def _start(self, lib: OwnedDLHandle, ctx: Int) raises:
        ref spec = self.options.spec[]
        var find = lib.get_function[Int]("EVP_CIPHER_fetch")
        var free = lib.get_function[NoneType]("EVP_CIPHER_free")
        var init = lib.get_function[Int32]("EVP_CipherInit_ex2")
        var mode = String("WRAP") if spec.mode == "AES-KW" else String(spec.mode[byte=4:])
        var name = String("AES-", len(self.key.key[].secret.value().data) * 8, "-", mode, "\0")
        clear_errors(lib)
        var algorithm = find(Int(0), name.as_bytes().unsafe_ptr(), Int(0))
        if not algorithm:
            _ = take_error(lib)
            raise invalid("Unsupported cipher")
        try:
            if spec.mode == "AES-KW":
                var flags = lib.get_function[NoneType]("EVP_CIPHER_CTX_set_flags")
                clear_errors(lib)
                flags(ctx, Int32(1))
            clear_errors(lib)
            var code = init(ctx, algorithm, Int(0), Int(0), Int32(self.encrypt), Int(0))
            require_success(lib, code, "Cipher initialization")
            if spec.mode == "AES-GCM":
                _control(lib, ctx, _IV_LENGTH, len(spec.vector), 0)
            var vector = Int(spec.vector.unsafe_ptr()) if len(spec.vector) else 0
            clear_errors(lib)
            code = init(ctx, Int(0), self.key.key[].secret.value().data.unsafe_ptr(), vector, Int32(self.encrypt), Int(0))
            require_success(lib, code, "Cipher key")
        finally:
            free(algorithm)

    def _transform(self, lib: OwnedDLHandle, ctx: Int, mut result: List[UInt8]) raises -> Int:
        ref spec = self.options.spec[]
        var at = Int(result.unsafe_ptr())
        var end = len(self.input.data)
        var tag = 0
        if spec.mode == "AES-GCM":
            tag = spec.amount // 8
            if not self.encrypt:
                end -= tag
                if end < 0:
                    raise invalid("Decryption failed")
                _control(lib, ctx, _SET_TAG, tag, Int(self.input.data.unsafe_ptr()) + end)
            _ = _update(lib, ctx, 0, Span(spec.extra))
        if spec.mode == "AES-KW" and (end % 8 != 0 or end < (16 if self.encrypt else 24)):
            raise invalid("Invalid wrapped size")
        var split = _split(spec.vector, spec.amount, end) if spec.mode == "AES-CTR" else end
        var used = _update(lib, ctx, at, Span(self.input.data)[:split])
        if split < end:
            self._restart(lib, ctx)
            used += _update(lib, ctx, at + used, Span(self.input.data)[split:end])
        used += _finish(lib, ctx, at + used)
        if self.encrypt and tag:
            _control(lib, ctx, _GET_TAG, tag, at + used)
            used += tag
        return used

    def _restart(self, lib: OwnedDLHandle, ctx: Int) raises:
        ref spec = self.options.spec[]
        var vector = spec.vector.copy()
        for i in range(spec.amount):
            vector[15 - i // 8] &= ~UInt8(1 << (i % 8))
        var init = lib.get_function[Int32]("EVP_CipherInit_ex2")
        clear_errors(lib)
        var code = init(ctx, Int(0), Int(0), vector.unsafe_ptr(), Int32(self.encrypt), Int(0))
        require_success(lib, code, "Cipher counter reset")


def cipherBytes(
    mut loop: Loop, options: NativeCipher, key: NativeCryptoKey, var data: List[UInt8], encrypt: Bool
) raises -> Pending[List[UInt8]]:
    return loop.work(_Cipher(options, key, Secret(data^), encrypt))
