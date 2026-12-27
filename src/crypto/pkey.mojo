from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from ..system.openssl import clear_errors, take_error
from .handles import NativeCryptoKey
from .material import Details, Key, PKey, invalid, require_success
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var i2d_PUBKEY: Function[Int32]
    var i2d_PKCS8_PRIV_KEY_INFO: Function[Int32]
    var i2d_ECDSA_SIG: Function[Int32]
    var d2i_PUBKEY: Function[Int]
    var d2i_PKCS8_PRIV_KEY_INFO: Function[Int]
    var d2i_ECDSA_SIG: Function[Int]
    var BN_bin2bn: Function[Int]
    var BN_num_bits: Function[Int32]
    var BN_bn2binpad: Function[Int32]
    var EVP_PKEY_get_bn_param: Function[Int32]
    var BN_clear_free: Function[NoneType]
    var EVP_PKEY_get_group_name: Function[Int32]
    var EVP_PKEY_CTX_new: Function[Int]
    var EVP_PKEY_CTX_free: Function[NoneType]
    var EVP_PKEY_public_check: Function[Int32]
    var EVP_PKEY_pairwise_check: Function[Int32]
    var EVP_PKEY_is_a: Function[Int32]
    var EVP_PKEY_get_bits: Function[Int32]
    var EVP_PKEY2PKCS8: Function[Int]
    var PKCS8_PRIV_KEY_INFO_free: Function[NoneType]
    var EVP_PKCS82PKEY: Function[Int]
    var EVP_PKEY_CTX_new_from_name: Function[Int]
    var EVP_PKEY_CTX_set_rsa_keygen_bits: Function[Int32]
    var EVP_PKEY_CTX_set1_rsa_keygen_pubexp: Function[Int32]
    var EVP_PKEY_keygen_init: Function[Int32]
    var EVP_PKEY_keygen: Function[Int32]
    var EVP_PKEY_CTX_set_group_name: Function[Int32]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.i2d_PUBKEY = crypto.get_function[Int32]("i2d_PUBKEY")
        self.i2d_PKCS8_PRIV_KEY_INFO = crypto.get_function[Int32]("i2d_PKCS8_PRIV_KEY_INFO")
        self.i2d_ECDSA_SIG = crypto.get_function[Int32]("i2d_ECDSA_SIG")
        self.d2i_PUBKEY = crypto.get_function[Int]("d2i_PUBKEY")
        self.d2i_PKCS8_PRIV_KEY_INFO = crypto.get_function[Int]("d2i_PKCS8_PRIV_KEY_INFO")
        self.d2i_ECDSA_SIG = crypto.get_function[Int]("d2i_ECDSA_SIG")
        self.BN_bin2bn = crypto.get_function[Int]("BN_bin2bn")
        self.BN_num_bits = crypto.get_function[Int32]("BN_num_bits")
        self.BN_bn2binpad = crypto.get_function[Int32]("BN_bn2binpad")
        self.EVP_PKEY_get_bn_param = crypto.get_function[Int32]("EVP_PKEY_get_bn_param")
        self.BN_clear_free = crypto.get_function[NoneType]("BN_clear_free")
        self.EVP_PKEY_get_group_name = crypto.get_function[Int32]("EVP_PKEY_get_group_name")
        self.EVP_PKEY_CTX_new = crypto.get_function[Int]("EVP_PKEY_CTX_new")
        self.EVP_PKEY_CTX_free = crypto.get_function[NoneType]("EVP_PKEY_CTX_free")
        self.EVP_PKEY_public_check = crypto.get_function[Int32]("EVP_PKEY_public_check")
        self.EVP_PKEY_pairwise_check = crypto.get_function[Int32]("EVP_PKEY_pairwise_check")
        self.EVP_PKEY_is_a = crypto.get_function[Int32]("EVP_PKEY_is_a")
        self.EVP_PKEY_get_bits = crypto.get_function[Int32]("EVP_PKEY_get_bits")
        self.EVP_PKEY2PKCS8 = crypto.get_function[Int]("EVP_PKEY2PKCS8")
        self.PKCS8_PRIV_KEY_INFO_free = crypto.get_function[NoneType]("PKCS8_PRIV_KEY_INFO_free")
        self.EVP_PKCS82PKEY = crypto.get_function[Int]("EVP_PKCS82PKEY")
        self.EVP_PKEY_CTX_new_from_name = crypto.get_function[Int]("EVP_PKEY_CTX_new_from_name")
        self.EVP_PKEY_CTX_set_rsa_keygen_bits = crypto.get_function[Int32]("EVP_PKEY_CTX_set_rsa_keygen_bits")
        self.EVP_PKEY_CTX_set1_rsa_keygen_pubexp = crypto.get_function[Int32]("EVP_PKEY_CTX_set1_rsa_keygen_pubexp")
        self.EVP_PKEY_keygen_init = crypto.get_function[Int32]("EVP_PKEY_keygen_init")
        self.EVP_PKEY_keygen = crypto.get_function[Int32]("EVP_PKEY_keygen")
        self.EVP_PKEY_CTX_set_group_name = crypto.get_function[Int32]("EVP_PKEY_CTX_set_group_name")


def _load_api() raises -> _API:
    return _API()


def family(details: Details) -> String:
    if details.name == "ECDH" or details.name == "ECDSA":
        return "EC"
    if details.name == "RSA-PSS" or details.name == "RSA-OAEP":
        return "RSA"
    return details.name


def group(details: Details) raises -> String:
    var curve = details.curve.value()
    if curve == "P-256":
        return "prime256v1"
    if curve == "P-384":
        return "secp384r1"
    if curve == "P-521":
        return "secp521r1"
    raise invalid("Unsupported curve")


def field_size(details: Details) -> Int:
    var curve = details.curve.value()
    return 32 if curve == "P-256" else 48 if curve == "P-384" else 66


def address(key: NativeCryptoKey) -> Int:
    return key.key[].asymmetric.value().address


def require_pointer(lib: OwnedDLHandle, value: Int, message: String) raises -> Int:
    if value == 0:
        _ = take_error(lib)
        raise invalid(message)
    return value


def from_bytes(lib: OwnedDLHandle, values: Span[UInt8, _]) raises -> Int:
    ref api = once["crypto_pkey"](_load_api)[]
    var read = api.BN_bin2bn
    clear_errors(lib)
    # BN_bin2bn needs the address of values for the call.
    return require_pointer(lib, read(values.unsafe_ptr(), Int32(len(values)), Int(0)), "Invalid key integer")


def integer_bytes(lib: OwnedDLHandle, number: Int, width: Int = 0) raises -> List[UInt8]:
    ref api = once["crypto_pkey"](_load_api)[]
    var count = api.BN_num_bits
    var export = api.BN_bn2binpad
    clear_errors(lib)
    var size = width if width else (Int(count(number)) + 7) // 8
    var result = List[UInt8](length=size, fill=0)
    clear_errors(lib)
    # OpenSSL needs the address of result for the call.
    if export(number, result.unsafe_ptr(), Int32(size)) != Int32(size):
        _ = take_error(lib)
        raise invalid("Key integer length")
    return result^


def component(lib: OwnedDLHandle, key: PKey, name: String, width: Int = 0) raises -> List[UInt8]:
    ref api = once["crypto_pkey"](_load_api)[]
    var get = api.EVP_PKEY_get_bn_param
    var release = api.BN_clear_free
    var number = 0
    var label = name + "\0"
    clear_errors(lib)
    # OpenSSL needs the address of label for the call.
    require_success(lib, get(key.address, label.as_bytes().unsafe_ptr(), Pointer(to=number)), "Missing key field")
    try:
        return integer_bytes(lib, number, width)
    finally:
        release(number)


def _check_group(lib: OwnedDLHandle, key: PKey, details: Details) raises:
    ref api = once["crypto_pkey"](_load_api)[]
    var read = api.EVP_PKEY_get_group_name
    var text = String()
    text.resize(80)
    var count = UInt(0)
    clear_errors(lib)
    # OpenSSL writes through the address of a sized output buffer.
    require_success(lib, read(key.address, text.unsafe_ptr_mut(), Int(80), Pointer(to=count)), "Missing curve")
    text.resize(Int(count))
    if text != group(details):
        raise invalid("Wrong curve")


def validate_import(mut key: PKey, details: Details) raises:
    ref api = once["crypto_pkey"](_load_api)[]
    if family(details) != "RSA" and family(details) != "EC":
        return
    ref lib = key.owner.crypto()
    var create = api.EVP_PKEY_CTX_new
    var free = api.EVP_PKEY_CTX_free
    var public = api.EVP_PKEY_public_check
    var pair = api.EVP_PKEY_pairwise_check
    clear_errors(lib)
    var ctx = require_pointer(lib, create(key.address, Int(0)), "Key check")
    try:
        clear_errors(lib)
        require_success(lib, public(ctx), "Invalid public key")
        if details.kind == "private":
            clear_errors(lib)
            require_success(lib, pair(ctx), "Inconsistent key components")
    finally:
        free(ctx)


def accept(var key: PKey, var details: Details) raises -> NativeCryptoKey:
    ref api = once["crypto_pkey"](_load_api)[]
    ref lib = key.owner.crypto()
    var test = api.EVP_PKEY_is_a
    var label = family(details) + "\0"
    clear_errors(lib)
    # OpenSSL needs the address of label for the call.
    require_success(lib, test(key.address, label.as_bytes().unsafe_ptr()), "Wrong key algorithm")
    if family(details) == "RSA":
        var measure = api.EVP_PKEY_get_bits
        clear_errors(lib)
        details.modulus = measure(key.address)
        details.exponent = component(lib, key, "e")
    elif family(details) == "EC":
        _check_group(lib, key, details)
    return NativeCryptoKey(ArcPointer(Key(details^, key^)))


def encode_der[name: StaticString](lib: OwnedDLHandle, address: Int) raises -> List[UInt8]:
    ref api = once["crypto_pkey"](_load_api)[]
    var write = api.i2d_PUBKEY if name == "i2d_PUBKEY" else api.i2d_PKCS8_PRIV_KEY_INFO if name == "i2d_PKCS8_PRIV_KEY_INFO" else api.i2d_ECDSA_SIG
    clear_errors(lib)
    var size = write(address, Int(0))
    if size <= 0:
        _ = take_error(lib)
        raise invalid("Key encoding failed")
    var output = List[UInt8](length=Int(size), fill=0)
    # OpenSSL needs the address of output for the call.
    var at = output.unsafe_ptr()
    clear_errors(lib)
    if write(address, Pointer(to=at)) != size:
        _ = take_error(lib)
        raise invalid("Key encoding failed")
    return output^


def decode_der[name: StaticString](lib: OwnedDLHandle, data: List[UInt8]) raises -> Int:
    ref api = once["crypto_pkey"](_load_api)[]
    var read = api.d2i_PUBKEY if name == "d2i_PUBKEY" else api.d2i_PKCS8_PRIV_KEY_INFO if name == "d2i_PKCS8_PRIV_KEY_INFO" else api.d2i_ECDSA_SIG
    # OpenSSL needs the address of data for the call.
    var pos = data.unsafe_ptr()
    clear_errors(lib)
    var value = read(Int(0), Pointer(to=pos), len(data))
    return require_pointer(lib, value, "Invalid key data")


def to_spki(lib: OwnedDLHandle, key: PKey) raises -> List[UInt8]:
    return encode_der["i2d_PUBKEY"](lib, key.address)


def to_pkcs8(lib: OwnedDLHandle, key: PKey) raises -> List[UInt8]:
    ref api = once["crypto_pkey"](_load_api)[]
    var convert = api.EVP_PKEY2PKCS8
    var release = api.PKCS8_PRIV_KEY_INFO_free
    clear_errors(lib)
    var record = require_pointer(lib, convert(key.address), "Private key encoding")
    try:
        return encode_der["i2d_PKCS8_PRIV_KEY_INFO"](lib, record)
    finally:
        release(record)


def from_der(lib: OwnedDLHandle, data: List[UInt8], private: Bool) raises -> Int:
    ref api = once["crypto_pkey"](_load_api)[]
    if not private:
        return decode_der["d2i_PUBKEY"](lib, data)
    var convert = api.EVP_PKCS82PKEY
    var release = api.PKCS8_PRIV_KEY_INFO_free
    var record = decode_der["d2i_PKCS8_PRIV_KEY_INFO"](lib, data)
    try:
        clear_errors(lib)
        return require_pointer(lib, convert(record), "Private key decoding")
    finally:
        release(record)


def context(lib: OwnedDLHandle, name: String) raises -> Int:
    ref api = once["crypto_pkey"](_load_api)[]
    var create = api.EVP_PKEY_CTX_new_from_name
    var label = name + "\0"
    clear_errors(lib)
    # EVP_PKEY_CTX_new_from_name needs the address of label for the call.
    return require_pointer(lib, create(Int(0), label.as_bytes().unsafe_ptr(), Int(0)), "Key context")


def _set_rsa(lib: OwnedDLHandle, ctx: Int, bits: Int32, exponent: List[UInt8]) raises:
    ref api = once["crypto_pkey"](_load_api)[]
    var set_bits = api.EVP_PKEY_CTX_set_rsa_keygen_bits
    var set_exp = api.EVP_PKEY_CTX_set1_rsa_keygen_pubexp
    var release = api.BN_clear_free
    clear_errors(lib)
    require_success(lib, set_bits(ctx, bits), "Invalid RSA modulus length")
    var number = from_bytes(lib, Span(exponent))
    try:
        clear_errors(lib)
        require_success(lib, set_exp(ctx, number), "Invalid RSA public exponent")
    finally:
        release(number)


def generate(lib: OwnedDLHandle, details: Details, bits: Int32, exponent: List[UInt8]) raises -> Int:
    var kind = family(details)
    var curve = group(details) if kind == "EC" else String()
    return generate_key(lib, kind, curve, bits, exponent)


def generate_key(lib: OwnedDLHandle, kind: String, name: String, bits: Int32, exponent: List[UInt8]) raises -> Int:
    ref api = once["crypto_pkey"](_load_api)[]
    var start = api.EVP_PKEY_keygen_init
    var create = api.EVP_PKEY_keygen
    var release = api.EVP_PKEY_CTX_free
    var ctx = context(lib, kind)
    try:
        clear_errors(lib)
        require_success(lib, start(ctx), "Key generation")
        if kind == "RSA":
            _set_rsa(lib, ctx, bits, exponent)
        elif kind == "EC":
            var set = api.EVP_PKEY_CTX_set_group_name
            var curve = name + "\0"
            clear_errors(lib)
            # OpenSSL needs the address of curve for the call.
            require_success(lib, set(ctx, curve.as_bytes().unsafe_ptr()), "Unsupported curve")
        var key = 0
        clear_errors(lib)
        require_success(lib, create(ctx, Pointer(to=key)), "Key generation")
        return key
    finally:
        release(ctx)
