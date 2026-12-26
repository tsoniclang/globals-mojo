from std.ffi import OwnedDLHandle
from ..system.openssl import clear_errors
from .handles import NativeCryptoKey
from .material import require_success
from .pkey import address, require_pointer


def _label(lib: OwnedDLHandle, ctx: Int, label: List[UInt8]) raises:
    var duplicate = lib.get_function[Int]("CRYPTO_memdup")
    var set = lib.get_function[Int32]("EVP_PKEY_CTX_set0_rsa_oaep_label")
    var free = lib.get_function[NoneType]("CRYPTO_free")
    clear_errors(lib)
    # OpenSSL needs the address of label for the call.
    var data = duplicate(label.unsafe_ptr(), len(label), Int(0), Int32(0))
    _ = require_pointer(lib, data, "OAEP label")
    try:
        clear_errors(lib)
        require_success(lib, set(ctx, data, Int32(len(label))), "OAEP label")
    except error:
        free(data, Int(0), Int32(0))
        raise error^


def _start(lib: OwnedDLHandle, ctx: Int, operation: String, hash: String, label: List[UInt8]) raises:
    var init = lib.get_function[Int32](operation + "_init")
    var set_padding = lib.get_function[Int32]("EVP_PKEY_CTX_set_rsa_padding")
    var set_hash = lib.get_function[Int32]("EVP_PKEY_CTX_set_rsa_oaep_md_name")
    var set_mask = lib.get_function[Int32]("EVP_PKEY_CTX_set_rsa_mgf1_md_name")
    var digest = hash.replace("-", "") + "\0"
    clear_errors(lib)
    require_success(lib, init(ctx), "OAEP initialization")
    clear_errors(lib)
    require_success(lib, set_padding(ctx, Int32(4)), "OAEP padding")
    clear_errors(lib)
    # OpenSSL needs the address of digest for the call.
    require_success(lib, set_hash(ctx, digest.as_bytes().unsafe_ptr(), Int(0)), "OAEP hash")
    clear_errors(lib)
    require_success(lib, set_mask(ctx, digest.as_bytes().unsafe_ptr(), Int(0)), "OAEP mask hash")
    if len(label):
        _label(lib, ctx, label)


def oaep(
    lib: OwnedDLHandle, key: NativeCryptoKey, label: List[UInt8], data: List[UInt8], encrypt: Bool
) raises -> List[UInt8]:
    var create = lib.get_function[Int]("EVP_PKEY_CTX_new")
    var free = lib.get_function[NoneType]("EVP_PKEY_CTX_free")
    var wipe = lib.get_function[NoneType]("OPENSSL_cleanse")
    var operation = String("EVP_PKEY_encrypt") if encrypt else String("EVP_PKEY_decrypt")
    var transform = lib.get_function[Int32](operation)
    clear_errors(lib)
    var ctx = require_pointer(lib, create(address(key), Int(0)), "OAEP allocation")
    try:
        _start(lib, ctx, operation, key.key[].info.hash.value(), label)
        var count = UInt(0)
        clear_errors(lib)
        # The native calls borrow addresses from live storage (data, result).
        var status = transform(ctx, Int(0), Pointer(to=count), data.unsafe_ptr(), len(data))
        require_success(lib, status, "OAEP length")
        var result = List[UInt8](length=Int(count), fill=0)
        clear_errors(lib)
        status = transform(ctx, result.unsafe_ptr(), Pointer(to=count), data.unsafe_ptr(), len(data))
        if status != 1:
            wipe(result.unsafe_ptr(), len(result))
            require_success(lib, status, "OAEP operation")
        result.resize(Int(count), 0)
        return result^
    finally:
        free(ctx)
