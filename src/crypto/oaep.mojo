from std.ffi import OwnedDLHandle
from ..system.openssl import clear_errors
from .handles import NativeCryptoKey
from .material import require_success
from .pkey import address, require_pointer
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_PKEY_encrypt_init: Function[Int32]
    var EVP_PKEY_decrypt_init: Function[Int32]
    var EVP_PKEY_encrypt: Function[Int32]
    var EVP_PKEY_decrypt: Function[Int32]
    var CRYPTO_memdup: Function[Int]
    var EVP_PKEY_CTX_set0_rsa_oaep_label: Function[Int32]
    var CRYPTO_free: Function[NoneType]
    var EVP_PKEY_CTX_set_rsa_padding: Function[Int32]
    var EVP_PKEY_CTX_set_rsa_oaep_md_name: Function[Int32]
    var EVP_PKEY_CTX_set_rsa_mgf1_md_name: Function[Int32]
    var EVP_PKEY_CTX_new: Function[Int]
    var EVP_PKEY_CTX_free: Function[NoneType]
    var OPENSSL_cleanse: Function[NoneType]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_PKEY_encrypt_init = crypto.get_function[Int32]("EVP_PKEY_encrypt_init")
        self.EVP_PKEY_decrypt_init = crypto.get_function[Int32]("EVP_PKEY_decrypt_init")
        self.EVP_PKEY_encrypt = crypto.get_function[Int32]("EVP_PKEY_encrypt")
        self.EVP_PKEY_decrypt = crypto.get_function[Int32]("EVP_PKEY_decrypt")
        self.CRYPTO_memdup = crypto.get_function[Int]("CRYPTO_memdup")
        self.EVP_PKEY_CTX_set0_rsa_oaep_label = crypto.get_function[Int32]("EVP_PKEY_CTX_set0_rsa_oaep_label")
        self.CRYPTO_free = crypto.get_function[NoneType]("CRYPTO_free")
        self.EVP_PKEY_CTX_set_rsa_padding = crypto.get_function[Int32]("EVP_PKEY_CTX_set_rsa_padding")
        self.EVP_PKEY_CTX_set_rsa_oaep_md_name = crypto.get_function[Int32]("EVP_PKEY_CTX_set_rsa_oaep_md_name")
        self.EVP_PKEY_CTX_set_rsa_mgf1_md_name = crypto.get_function[Int32]("EVP_PKEY_CTX_set_rsa_mgf1_md_name")
        self.EVP_PKEY_CTX_new = crypto.get_function[Int]("EVP_PKEY_CTX_new")
        self.EVP_PKEY_CTX_free = crypto.get_function[NoneType]("EVP_PKEY_CTX_free")
        self.OPENSSL_cleanse = crypto.get_function[NoneType]("OPENSSL_cleanse")


def _load_api() raises -> _API:
    return _API()


def _label(lib: OwnedDLHandle, ctx: Int, label: List[UInt8]) raises:
    ref api = once["crypto_oaep"](_load_api)[]
    var duplicate = api.CRYPTO_memdup
    var set = api.EVP_PKEY_CTX_set0_rsa_oaep_label
    var free = api.CRYPTO_free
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


def _start(lib: OwnedDLHandle, ctx: Int, encrypt: Bool, hash: String, label: List[UInt8]) raises:
    ref api = once["crypto_oaep"](_load_api)[]
    var init = api.EVP_PKEY_encrypt_init if encrypt else api.EVP_PKEY_decrypt_init
    var set_padding = api.EVP_PKEY_CTX_set_rsa_padding
    var set_hash = api.EVP_PKEY_CTX_set_rsa_oaep_md_name
    var set_mask = api.EVP_PKEY_CTX_set_rsa_mgf1_md_name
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
    ref api = once["crypto_oaep"](_load_api)[]
    var create = api.EVP_PKEY_CTX_new
    var free = api.EVP_PKEY_CTX_free
    var wipe = api.OPENSSL_cleanse
    var transform = api.EVP_PKEY_encrypt if encrypt else api.EVP_PKEY_decrypt
    clear_errors(lib)
    var ctx = require_pointer(lib, create(address(key), Int(0)), "OAEP allocation")
    try:
        _start(lib, ctx, encrypt, key.key[].info.hash.value(), label)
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
