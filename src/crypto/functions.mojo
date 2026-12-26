from std.ffi import OwnedDLHandle
from ..network.openssl import clear_errors, take_error
from .material import require_success


comptime IV_LENGTH = Int32(0x09)
comptime GET_TAG = Int32(0x10)
comptime SET_TAG = Int32(0x11)


def digest(lib: OwnedDLHandle, algorithm: String, data: Span[UInt8, _]) raises -> List[UInt8]:
    var hash = lib.get_function[Int32]("EVP_Q_digest")
    var output = List[UInt8](length=64, fill=0)
    var size = UInt(0)
    var name = algorithm + "\0"
    clear_errors(lib)
    if hash(Int(0), name.as_bytes().unsafe_ptr(), Int(0), data.unsafe_ptr(),
            len(data), output.unsafe_ptr(), Pointer(to=size)) != 1:
        _ = take_error(lib)
        raise Error("ERR_INVALID_ARG_VALUE: Digest failed")
    output.resize(Int(size), 0)
    return output^


def control(lib: OwnedDLHandle, ctx: Int, op: Int32, amount: Int, at: Int) raises:
    var control = lib.get_function[Int32]("EVP_CIPHER_CTX_ctrl")
    clear_errors(lib)
    require_success(lib, control(ctx, op, Int32(amount), at), "Cipher parameters")


def update(lib: OwnedDLHandle, ctx: Int, output: Int, data: Span[UInt8, _]) raises -> Int:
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


def finish(lib: OwnedDLHandle, ctx: Int, to: Int) raises -> Int:
    var finish = lib.get_function[Int32]("EVP_CipherFinal_ex")
    var written = Int32(0)
    clear_errors(lib)
    require_success(lib, finish(ctx, to, Pointer(to=written)), "Cipher finish")
    return Int(written)
