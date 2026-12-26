from std.ffi import OwnedDLHandle
from ..system.openssl import clear_errors, take_error
from .pkey import address, require_pointer
from .handles import NativeCryptoKey
from .material import Secret, invalid, require_success
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_PKEY_CTX_set1_hkdf_salt: Function[Int32]
    var EVP_PKEY_CTX_set1_hkdf_key: Function[Int32]
    var EVP_PKEY_CTX_add1_hkdf_info: Function[Int32]
    var PKCS5_PBKDF2_HMAC: Function[Int32]
    var EVP_PKEY_CTX_new_from_name: Function[Int]
    var EVP_PKEY_CTX_free: Function[NoneType]
    var EVP_PKEY_derive_init: Function[Int32]
    var EVP_PKEY_CTX_set_hkdf_md: Function[Int32]
    var EVP_PKEY_derive: Function[Int32]
    var EVP_PKEY_CTX_new: Function[Int]
    var EVP_PKEY_derive_set_peer: Function[Int32]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_PKEY_CTX_set1_hkdf_salt = crypto.get_function[Int32]("EVP_PKEY_CTX_set1_hkdf_salt")
        self.EVP_PKEY_CTX_set1_hkdf_key = crypto.get_function[Int32]("EVP_PKEY_CTX_set1_hkdf_key")
        self.EVP_PKEY_CTX_add1_hkdf_info = crypto.get_function[Int32]("EVP_PKEY_CTX_add1_hkdf_info")
        self.PKCS5_PBKDF2_HMAC = crypto.get_function[Int32]("PKCS5_PBKDF2_HMAC")
        self.EVP_PKEY_CTX_new_from_name = crypto.get_function[Int]("EVP_PKEY_CTX_new_from_name")
        self.EVP_PKEY_CTX_free = crypto.get_function[NoneType]("EVP_PKEY_CTX_free")
        self.EVP_PKEY_derive_init = crypto.get_function[Int32]("EVP_PKEY_derive_init")
        self.EVP_PKEY_CTX_set_hkdf_md = crypto.get_function[Int32]("EVP_PKEY_CTX_set_hkdf_md")
        self.EVP_PKEY_derive = crypto.get_function[Int32]("EVP_PKEY_derive")
        self.EVP_PKEY_CTX_new = crypto.get_function[Int]("EVP_PKEY_CTX_new")
        self.EVP_PKEY_derive_set_peer = crypto.get_function[Int32]("EVP_PKEY_derive_set_peer")


def _load_api() raises -> _API:
    return _API()


def _hkdf_input(lib: OwnedDLHandle, ctx: Int, supply: Function[Int32], data: Span[UInt8, _]) raises:
    clear_errors(lib)
    # OpenSSL needs the address of data for the call.
    require_success(lib, supply(ctx, data.unsafe_ptr(), Int32(len(data))), "Invalid HKDF parameter")


@fieldwise_init
struct Derivation(Movable):
    var md: Int

    def pbkdf(
        self, lib: OwnedDLHandle, data: Span[UInt8, _], salt: Span[UInt8, _],
        iterations: Int32, mut output: List[UInt8]
    ) raises:
        ref api = once["crypto_derivation"](_load_api)[]
        var derive = api.PKCS5_PBKDF2_HMAC
        clear_errors(lib)
        # The native calls borrow addresses from live storage (data, salt, output).
        var code = derive(data.unsafe_ptr(), Int32(len(data)), salt.unsafe_ptr(), Int32(len(salt)),
                          iterations, self.md, Int32(len(output)), output.unsafe_ptr())
        require_success(lib, code, "PBKDF2 failed")

    def hkdf(
        self, lib: OwnedDLHandle, key: Span[UInt8, _], salt: Span[UInt8, _],
        info: Span[UInt8, _], mut output: List[UInt8]
    ) raises:
        ref api = once["crypto_derivation"](_load_api)[]
        var context = api.EVP_PKEY_CTX_new_from_name
        var close = api.EVP_PKEY_CTX_free
        var start = api.EVP_PKEY_derive_init
        var set_md = api.EVP_PKEY_CTX_set_hkdf_md
        var derive = api.EVP_PKEY_derive
        var label = String("HKDF\0")
        clear_errors(lib)
        # The native calls borrow addresses from live storage (label, output).
        var ctx = context(Int(0), label.as_bytes().unsafe_ptr(), Int(0))
        if ctx == 0:
            _ = take_error(lib)
            raise invalid("HKDF initialization")
        try:
            clear_errors(lib)
            require_success(lib, start(ctx), "HKDF initialization")
            clear_errors(lib)
            require_success(lib, set_md(ctx, self.md), "HKDF digest")
            _hkdf_input(lib, ctx, api.EVP_PKEY_CTX_set1_hkdf_key, key)
            _hkdf_input(lib, ctx, api.EVP_PKEY_CTX_set1_hkdf_salt, salt)
            _hkdf_input(lib, ctx, api.EVP_PKEY_CTX_add1_hkdf_info, info)
            var size = UInt(len(output))
            clear_errors(lib)
            require_success(lib, derive(ctx, output.unsafe_ptr(), Pointer(to=size)), "HKDF failed")
            if size != UInt(len(output)):
                raise invalid("Wrong HKDF output length")
        finally:
            close(ctx)


def agreement(lib: OwnedDLHandle, key: NativeCryptoKey, peer: NativeCryptoKey) raises -> Secret:
    ref api = once["crypto_derivation"](_load_api)[]
    var context = api.EVP_PKEY_CTX_new
    var close = api.EVP_PKEY_CTX_free
    var start = api.EVP_PKEY_derive_init
    var connect = api.EVP_PKEY_derive_set_peer
    var agree = api.EVP_PKEY_derive
    clear_errors(lib)
    var ctx = require_pointer(lib, context(address(key), Int(0)), "Agreement context")
    try:
        clear_errors(lib)
        require_success(lib, start(ctx), "Agreement setup")
        clear_errors(lib)
        require_success(lib, connect(ctx, address(peer)), "Wrong peer key")
        var length = UInt(0)
        clear_errors(lib)
        require_success(lib, agree(ctx, Int(0), Pointer(to=length)), "Agreement size")
        var shared = Secret(List[UInt8](length=Int(length), fill=0))
        clear_errors(lib)
        # OpenSSL needs the address of shared.data for the call.
        require_success(lib, agree(ctx, shared.data.unsafe_ptr(), Pointer(to=length)), "Agreement failed")
        shared.data.shrink(Int(length))
        return shared^
    finally:
        close(ctx)
