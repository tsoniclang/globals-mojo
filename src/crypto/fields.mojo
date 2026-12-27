from std.ffi import OwnedDLHandle
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..system.openssl import OpenSSL, clear_errors
from ..text.base64 import decodeText, encodeBytes
from .handles import NativeCryptoKey
from .keys import NativeSpec
from .material import Details, PKey, Secret, invalid, require_success
from .pkey import accept, validate_import, component, context, family, field_size, group, require_pointer
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_PKEY_get_raw_private_key: Function[Int32]
    var EVP_PKEY_get_raw_public_key: Function[Int32]
    var EVP_PKEY_new_raw_private_key_ex: Function[Int]
    var EVP_PKEY_new_raw_public_key_ex: Function[Int]
    var BN_secure_new: Function[Int]
    var BN_clear_free: Function[NoneType]
    var BN_bin2bn: Function[Int]
    var OSSL_PARAM_BLD_to_param: Function[Int]
    var OSSL_PARAM_free: Function[NoneType]
    var EVP_PKEY_CTX_free: Function[NoneType]
    var EVP_PKEY_fromdata_init: Function[Int32]
    var EVP_PKEY_fromdata: Function[Int32]
    var OSSL_PARAM_BLD_push_BN: Function[Int32]
    var OSSL_PARAM_BLD_push_utf8_string: Function[Int32]
    var OSSL_PARAM_BLD_push_octet_string: Function[Int32]
    var OSSL_PARAM_BLD_new: Function[Int]
    var OSSL_PARAM_BLD_free: Function[NoneType]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_PKEY_get_raw_private_key = crypto.get_function[Int32]("EVP_PKEY_get_raw_private_key")
        self.EVP_PKEY_get_raw_public_key = crypto.get_function[Int32]("EVP_PKEY_get_raw_public_key")
        self.EVP_PKEY_new_raw_private_key_ex = crypto.get_function[Int]("EVP_PKEY_new_raw_private_key_ex")
        self.EVP_PKEY_new_raw_public_key_ex = crypto.get_function[Int]("EVP_PKEY_new_raw_public_key_ex")
        self.BN_secure_new = crypto.get_function[Int]("BN_secure_new")
        self.BN_clear_free = crypto.get_function[NoneType]("BN_clear_free")
        self.BN_bin2bn = crypto.get_function[Int]("BN_bin2bn")
        self.OSSL_PARAM_BLD_to_param = crypto.get_function[Int]("OSSL_PARAM_BLD_to_param")
        self.OSSL_PARAM_free = crypto.get_function[NoneType]("OSSL_PARAM_free")
        self.EVP_PKEY_CTX_free = crypto.get_function[NoneType]("EVP_PKEY_CTX_free")
        self.EVP_PKEY_fromdata_init = crypto.get_function[Int32]("EVP_PKEY_fromdata_init")
        self.EVP_PKEY_fromdata = crypto.get_function[Int32]("EVP_PKEY_fromdata")
        self.OSSL_PARAM_BLD_push_BN = crypto.get_function[Int32]("OSSL_PARAM_BLD_push_BN")
        self.OSSL_PARAM_BLD_push_utf8_string = crypto.get_function[Int32]("OSSL_PARAM_BLD_push_utf8_string")
        self.OSSL_PARAM_BLD_push_octet_string = crypto.get_function[Int32]("OSSL_PARAM_BLD_push_octet_string")
        self.OSSL_PARAM_BLD_new = crypto.get_function[Int]("OSSL_PARAM_BLD_new")
        self.OSSL_PARAM_BLD_free = crypto.get_function[NoneType]("OSSL_PARAM_BLD_free")


def _load_api() raises -> _API:
    return _API()


def _rsa_names() -> List[String]:
    return [
        "n\0", "e\0", "d\0", "rsa-factor1\0", "rsa-factor2\0",
        "rsa-exponent1\0", "rsa-exponent2\0", "rsa-coefficient1\0",
    ]


def _decode(field: String, length: Int = 0) raises -> Secret:
    var value = decodeText(field, True)
    if not value:
        raise invalid("Invalid Base64url in JWK")
    var secret = Secret(value.take())
    if len(secret.data) == 0 or (length and len(secret.data) != length):
        raise invalid("Invalid key field length")
    return secret^


def _encoded(var data: List[UInt8]) raises -> String:
    var value = Secret(data^)
    return encodeBytes(Span(value.data), True)


def _integer(lib: OwnedDLHandle, bytes: List[UInt8]) raises -> Int:
    ref api = once["crypto_fields"](_load_api)[]
    var allocate = api.BN_secure_new
    var free = api.BN_clear_free
    var read = api.BN_bin2bn
    clear_errors(lib)
    var number = require_pointer(lib, allocate(), "Key field allocation")
    try:
        clear_errors(lib)
        # OpenSSL needs the address of bytes for the call.
        return require_pointer(lib, read(bytes.unsafe_ptr(), Int32(len(bytes)), number), "Invalid key field")
    except err:
        free(number)
        raise err^


def _construct(lib: OwnedDLHandle, builder: Int, spec: Details) raises -> Int:
    ref api = once["crypto_fields"](_load_api)[]
    var build = api.OSSL_PARAM_BLD_to_param
    var release = api.OSSL_PARAM_free
    var free = api.EVP_PKEY_CTX_free
    var init = api.EVP_PKEY_fromdata_init
    var read = api.EVP_PKEY_fromdata
    var ctx = context(lib, family(spec))
    try:
        clear_errors(lib)
        require_success(lib, init(ctx), "Key import")
        clear_errors(lib)
        var params = require_pointer(lib, build(builder), "Key parameters")
        try:
            var key = 0
            var selection = Int32(0x87 if spec.kind == "private" else 0x86)
            clear_errors(lib)
            require_success(lib, read(ctx, Pointer(to=key), selection, params), "Invalid key")
            return key
        finally:
            release(params)
    finally:
        free(ctx)


def _rsa(lib: OwnedDLHandle, builder: Int, spec: Details, fields: List[String], names: List[String]) raises -> Int:
    ref api = once["crypto_fields"](_load_api)[]
    var supply = api.OSSL_PARAM_BLD_push_BN
    var free = api.BN_clear_free
    var numbers = List[Int]()
    try:
        for i in range(len(fields)):
            var value = _decode(fields[i])
            var n = _integer(lib, value.data)
            numbers.append(n)
            clear_errors(lib)
            # OpenSSL needs a byte address while the string is live.
            require_success(lib, supply(builder, names[i].as_bytes().unsafe_ptr(), n), "Invalid RSA component")
        return _construct(lib, builder, spec)
    finally:
        for number in numbers:
            free(number)


@fieldwise_init
struct _Parameters(Movable):
    var names: List[String]
    var curve: String

    def push(
        self, lib: OwnedDLHandle, builder: Int, spec: Details, public: List[UInt8], fields: List[String]
    ) raises -> Int:
        ref api = once["crypto_fields"](_load_api)[]
        var set_group = api.OSSL_PARAM_BLD_push_utf8_string
        var set_point = api.OSSL_PARAM_BLD_push_octet_string
        var set_secret = api.OSSL_PARAM_BLD_push_BN
        var free = api.BN_clear_free
        ref names = self.names
        ref curve = self.curve
        clear_errors(lib)
        # The native calls borrow addresses from live storage (curve, public).
        var status = set_group(builder, names[0].as_bytes().unsafe_ptr(), curve.as_bytes().unsafe_ptr(), Int(0))
        require_success(lib, status, "EC group")
        clear_errors(lib)
        status = set_point(builder, names[1].as_bytes().unsafe_ptr(), public.unsafe_ptr(), len(public))
        require_success(lib, status, "Invalid EC point")
        var n = 0
        try:
            if spec.kind == "private":
                var value = _decode(fields[2], field_size(spec))
                n = _integer(lib, value.data)
                clear_errors(lib)
                require_success(lib, set_secret(builder, names[2].as_bytes().unsafe_ptr(), n), "EC private component")
            return _construct(lib, builder, spec)
        finally:
            if n:
                free(n)


def _ec(
    lib: OwnedDLHandle, builder: Int, spec: Details, public: List[UInt8], fields: List[String]
) raises -> Int:
    # The builder retains the names and curve until parameter conversion.
    var labels = _Parameters(["group\0", "pub\0", "priv\0"], group(spec) + "\0")
    return labels.push(lib, builder, spec, public, fields)


def _raw(lib: OwnedDLHandle, key: PKey, private: Bool) raises -> List[UInt8]:
    ref api = once["crypto_fields"](_load_api)[]
    var get = api.EVP_PKEY_get_raw_private_key if private else api.EVP_PKEY_get_raw_public_key
    var count = UInt(32)
    var data = List[UInt8](length=32, fill=0)
    clear_errors(lib)
    # OpenSSL needs the address of data for the call.
    require_success(lib, get(key.address, data.unsafe_ptr(), Pointer(to=count)), "Raw key export")
    return data^


def _compact(lib: OwnedDLHandle, spec: Details, data: List[UInt8]) raises -> Int:
    ref api = once["crypto_fields"](_load_api)[]
    var secret = spec.kind == "private"
    var new = api.EVP_PKEY_new_raw_private_key_ex if secret else api.EVP_PKEY_new_raw_public_key_ex
    var algorithm = spec.name + "\0"
    clear_errors(lib)
    # The native calls borrow addresses from live storage (algorithm, data).
    var key = new(Int(0), algorithm.as_bytes().unsafe_ptr(), Int(0), data.unsafe_ptr(), len(data))
    return require_pointer(lib, key, "Invalid raw key")


def _build(lib: OwnedDLHandle, spec: Details, fields: List[String], point: List[UInt8]) raises -> Int:
    ref api = once["crypto_fields"](_load_api)[]
    var create = api.OSSL_PARAM_BLD_new
    var release = api.OSSL_PARAM_BLD_free
    clear_errors(lib)
    var builder = require_pointer(lib, create(), "Key parameter allocation")
    try:
        if family(spec) == "RSA":
            return _rsa(lib, builder, spec, fields, _rsa_names())
        return _ec(lib, builder, spec, point, fields)
    finally:
        release(builder)


def _point(fields: List[String], width: Int) raises -> List[UInt8]:
    var x = _decode(fields[0], width)
    var y = _decode(fields[1], width)
    var output = List[UInt8](capacity=width * 2 + 1)
    output.append(4)
    output.extend(x.data.copy())
    output.extend(y.data.copy())
    return output^


@fieldwise_init
struct _Read(Work):
    comptime Result = NativeCryptoKey
    var spec: NativeSpec
    var fields: List[String]
    var bytes: List[UInt8]

    def run(deinit self) raises -> NativeCryptoKey:
        var key = PKey()
        self._read(key)
        validate_import(key, self.spec.info[])
        return accept(key^, self.spec.info[].copy())

    def _read(self, mut key: PKey) raises:
        ref info = self.spec.info[]
        ref lib = key.owner.crypto()
        if family(info) == "RSA":
            key.address = _build(lib, info, self.fields, self.bytes)
        elif family(info) == "EC":
            if len(self.fields):
                var point = _point(self.fields, field_size(info))
                key.address = _build(lib, info, self.fields, point)
            else:
                key.address = _build(lib, info, self.fields, self.bytes)
        elif len(self.fields):
            var x = _decode(self.fields[0], 32)
            if info.kind == "private":
                var secret = _decode(self.fields[1], 32)
                key.address = _compact(lib, info, secret.data)
                if _raw(lib, key, False) != x.data:
                    raise invalid("Inconsistent public and private components")
            else:
                key.address = _compact(lib, info, x.data)
        else:
            key.address = _compact(lib, info, self.bytes)


def importPublic(mut loop: Loop, spec: NativeSpec, var data: List[UInt8]) -> Pending[NativeCryptoKey]:
    return loop.work(_Read(spec, [], data^))


def importFields(mut loop: Loop, spec: NativeSpec, var fields: List[String]) -> Pending[NativeCryptoKey]:
    return loop.work(_Read(spec, fields^, []))


@fieldwise_init
struct _ExportPublic(Work):
    comptime Result = List[UInt8]
    var key: NativeCryptoKey

    def run(deinit self) raises -> List[UInt8]:
        var owner = OpenSSL()
        return self._export(owner.crypto())

    def _export(self, lib: OwnedDLHandle) raises -> List[UInt8]:
        ref spec = self.key.key[].info
        if not spec.extractable or spec.kind != "public" or family(spec) == "RSA":
            raise invalid("Invalid raw key export")
        if family(spec) != "EC":
            return _raw(lib, self.key.key[].asymmetric.value(), False)
        var width = field_size(spec)
        var point = List[UInt8](capacity=1 + 2 * width)
        point.append(4)
        point.extend(component(lib, self.key.key[].asymmetric.value(), "qx", width))
        point.extend(component(lib, self.key.key[].asymmetric.value(), "qy", width))
        return point^


@fieldwise_init
struct _ExportFields(Work):
    comptime Result = List[String]
    var key: NativeCryptoKey

    def run(deinit self) raises -> List[String]:
        var owner = OpenSSL()
        return self._export(owner.crypto())

    def _export(self, lib: OwnedDLHandle) raises -> List[String]:
        ref spec = self.key.key[].info
        if not spec.extractable:
            raise invalid("Key is not extractable")
        if spec.kind == "secret":
            return [encodeBytes(Span(self.key.key[].secret.value().data), True)]
        var private = spec.kind == "private"
        ref key = self.key.key[].asymmetric.value()
        var fields = List[String]()
        if family(spec) == "RSA":
            var names = _rsa_names()
            for i in range(8 if private else 2):
                fields.append(_encoded(component(lib, key, names[i])))
        elif family(spec) == "EC":
            var width = field_size(spec)
            fields.append(_encoded(component(lib, key, "qx", width)))
            fields.append(_encoded(component(lib, key, "qy", width)))
            if private:
                fields.append(_encoded(component(lib, key, "priv", width)))
        else:
            fields.append(_encoded(_raw(lib, key, False)))
            if private:
                fields.append(_encoded(_raw(lib, key, True)))
        return fields^


def exportPublic(mut loop: Loop, key: NativeCryptoKey) -> Pending[List[UInt8]]:
    return loop.work(_ExportPublic(key))


def exportFields(mut loop: Loop, key: NativeCryptoKey) -> Pending[List[String]]:
    return loop.work(_ExportFields(key))
