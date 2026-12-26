from std.ffi import OwnedDLHandle
from ..system.openssl import clear_errors, take_error, digest_calls
from ..system.loader import service
from .material import require_success
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_CIPHER_CTX_ctrl: Function[Int32]
    var EVP_CipherUpdate: Function[Int32]
    var EVP_CipherFinal_ex: Function[Int32]
    var EVP_DigestSign: Function[Int32]
    var EVP_DigestVerify: Function[Int32]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_CIPHER_CTX_ctrl = crypto.get_function[Int32]("EVP_CIPHER_CTX_ctrl")
        self.EVP_CipherUpdate = crypto.get_function[Int32]("EVP_CipherUpdate")
        self.EVP_CipherFinal_ex = crypto.get_function[Int32]("EVP_CipherFinal_ex")
        self.EVP_DigestSign = crypto.get_function[Int32]("EVP_DigestSign")
        self.EVP_DigestVerify = crypto.get_function[Int32]("EVP_DigestVerify")


def _load_api() raises -> _API:
    return _API()


comptime IV_LENGTH = Int32(0x09)
comptime GET_TAG = Int32(0x10)
comptime SET_TAG = Int32(0x11)


def digest(algorithm: String, data: Span[UInt8, _]) raises -> List[UInt8]:
    ref calls = service["one_digest"](digest_calls)[]
    var output = List[UInt8](length=64, fill=0)
    var size = UInt(0)
    var name = algorithm + "\0"
    calls.clear()
    # The native calls borrow addresses from live storage (name, data, output).
    if calls.hash(Int(0), name.as_bytes().unsafe_ptr(), Int(0), data.unsafe_ptr(),
            len(data), output.unsafe_ptr(), Pointer(to=size)) != 1:
        if calls.error() != 0:
            calls.clear()
        raise Error("ERR_INVALID_ARG_VALUE: Digest failed")
    output.resize(Int(size), 0)
    return output^


def control(lib: OwnedDLHandle, ctx: Int, op: Int32, amount: Int, at: Int) raises:
    ref api = once["crypto_functions"](_load_api)[]
    var control = api.EVP_CIPHER_CTX_ctrl
    clear_errors(lib)
    require_success(lib, control(ctx, op, Int32(amount), at), "Cipher parameters")


def update(lib: OwnedDLHandle, ctx: Int, output: Int, data: Span[UInt8, _]) raises -> Int:
    ref api = once["crypto_functions"](_load_api)[]
    var update = api.EVP_CipherUpdate
    var count = 0
    var pos = 0
    while pos < len(data):
        var size = Int32(min(1 << 30, len(data) - pos))
        var written = Int32(0)
        var to = 0 if output == 0 else output + count
        clear_errors(lib)
        # OpenSSL receives the offset into live storage with the remaining length.
        var status = update(ctx, to, Pointer(to=written), data.unsafe_ptr().unsafe_offset(pos), size)
        require_success(lib, status, "Cipher update")
        count += Int(written)
        pos += Int(size)
    return count


def finish(lib: OwnedDLHandle, ctx: Int, to: Int) raises -> Int:
    ref api = once["crypto_functions"](_load_api)[]
    var finish = api.EVP_CipherFinal_ex
    var written = Int32(0)
    clear_errors(lib)
    require_success(lib, finish(ctx, to, Pointer(to=written)), "Cipher finish")
    return Int(written)


def sign_value(lib: OwnedDLHandle, ctx: Int, data: Span[UInt8, _]) raises -> List[UInt8]:
    ref api = once["crypto_functions"](_load_api)[]
    var compute = api.EVP_DigestSign
    var count = UInt(0)
    clear_errors(lib)
    # The native calls borrow addresses from live storage (data, signature).
    var status = compute(ctx, Int(0), Pointer(to=count), data.unsafe_ptr(), len(data))
    require_success(lib, status, "Signature length")
    var signature = List[UInt8](length=Int(count), fill=0)
    clear_errors(lib)
    status = compute(ctx, signature.unsafe_ptr(), Pointer(to=count), data.unsafe_ptr(), len(data))
    require_success(lib, status, "Signing failed")
    signature.resize(Int(count), 0)
    return signature^


def verify_value(lib: OwnedDLHandle, ctx: Int, signature: Span[UInt8, _], data: Span[UInt8, _]) raises -> Bool:
    ref api = once["crypto_functions"](_load_api)[]
    var check = api.EVP_DigestVerify
    clear_errors(lib)
    # The native calls borrow addresses from live storage (signature, data).
    var result = check(ctx, signature.unsafe_ptr(), len(signature), data.unsafe_ptr(), len(data))
    if result != 1:
        _ = take_error(lib)
    return result == 1
