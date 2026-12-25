from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..network.openssl import OpenSSL, clear_errors, take_error
from .pkey import address, require_pointer
from .handles import NativeCryptoKey
from .keys import NativeSpec
from .material import Key, Secret, invalid, require_success


@fieldwise_init
struct _Inputs(Movable):
    var hash: String
    var salt: List[UInt8]
    var info: List[UInt8]
    var iterations: Int32
    var peer: Optional[NativeCryptoKey]


@fieldwise_init
struct NativeDerivation(ImplicitlyCopyable, Identifiable):
    var input: ArcPointer[_Inputs]

    def __is__(self, other: Self) -> Bool:
        return self.input is other.input


def keyInput(
    hash: String, var salt: List[UInt8], var info: List[UInt8], iterations: Int32
) -> NativeDerivation:
    return NativeDerivation(ArcPointer(_Inputs(hash, salt^, info^, iterations, None)))


def _hkdf_input(lib: OwnedDLHandle, ctx: Int, name: String, data: List[UInt8]) raises:
    var supply = lib.get_function[Int32](name)
    clear_errors(lib)
    require_success(lib, supply(ctx, data.unsafe_ptr(), Int32(len(data))), "Invalid HKDF parameter")


def _hash(lib: OwnedDLHandle, name: String) raises -> Int:
    var lookup = lib.get_function[Int]("EVP_get_digestbyname")
    var label = name.replace("-", "") + "\0"
    clear_errors(lib)
    var md = lookup(label.as_bytes().unsafe_ptr())
    if md == 0:
        _ = take_error(lib)
        raise invalid("Unsupported digest")
    return md


@fieldwise_init
struct _Derive(Work):
    comptime Result = List[UInt8]
    var parameters: NativeDerivation
    var key: NativeCryptoKey
    var size: Int
    var excess: Int

    def run(deinit self) raises -> List[UInt8]:
        var owner = OpenSSL()
        var data = List[UInt8](length=self.size, fill=0)
        ref lib = owner.crypto()
        var wipe = lib.get_function[NoneType]("OPENSSL_cleanse")
        try:
            self._fill(lib, data)
        except error:
            wipe(data.unsafe_ptr(), len(data))
            raise error^
        if self.excess:
            data[self.size - 1] &= UInt8(255 << self.excess)
        return data^

    def _fill(self, lib: OwnedDLHandle, mut output: List[UInt8]) raises:
        if self.parameters.input[].peer:
            _agreement(lib, self.key, self.parameters.input[].peer.value(), output)
            return
        var md = _hash(lib, self.parameters.input[].hash)
        if self.key.key[].info.name == "HKDF":
            self._hkdf(lib, md, output)
        else:
            self._pbkdf(lib, md, output)

    def _pbkdf(self, lib: OwnedDLHandle, md: Int, mut output: List[UInt8]) raises:
        ref params = self.parameters.input[]
        ref data = self.key.key[].secret.value().data
        var derive = lib.get_function[Int32]("PKCS5_PBKDF2_HMAC")
        clear_errors(lib)
        var code = derive(data.unsafe_ptr(), Int32(len(data)), params.salt.unsafe_ptr(), Int32(len(params.salt)),
                          params.iterations, md, Int32(len(output)), output.unsafe_ptr())
        require_success(lib, code, "PBKDF2 failed")

    def _hkdf(self, lib: OwnedDLHandle, md: Int, mut output: List[UInt8]) raises:
        var context = lib.get_function[Int]("EVP_PKEY_CTX_new_from_name")
        var close = lib.get_function[NoneType]("EVP_PKEY_CTX_free")
        var start = lib.get_function[Int32]("EVP_PKEY_derive_init")
        var set_md = lib.get_function[Int32]("EVP_PKEY_CTX_set_hkdf_md")
        var derive = lib.get_function[Int32]("EVP_PKEY_derive")
        var label = String("HKDF\0")
        clear_errors(lib)
        var ctx = context(Int(0), label.as_bytes().unsafe_ptr(), Int(0))
        if ctx == 0:
            _ = take_error(lib)
            raise invalid("HKDF initialization")
        try:
            clear_errors(lib)
            require_success(lib, start(ctx), "HKDF initialization")
            clear_errors(lib)
            require_success(lib, set_md(ctx, md), "HKDF digest")
            _hkdf_input(lib, ctx, "EVP_PKEY_CTX_set1_hkdf_key", self.key.key[].secret.value().data)
            _hkdf_input(lib, ctx, "EVP_PKEY_CTX_set1_hkdf_salt", self.parameters.input[].salt)
            _hkdf_input(lib, ctx, "EVP_PKEY_CTX_add1_hkdf_info", self.parameters.input[].info)
            var size = UInt(len(output))
            clear_errors(lib)
            require_success(lib, derive(ctx, output.unsafe_ptr(), Pointer(to=size)), "HKDF failed")
            if size != UInt(len(output)):
                raise invalid("Wrong HKDF output length")
        finally:
            close(ctx)


@fieldwise_init
struct _DeriveKey(Work):
    comptime Result = NativeCryptoKey
    var operation: _Derive
    var output: NativeSpec

    def run(deinit self) raises -> NativeCryptoKey:
        var secret = Secret(List[UInt8](length=self.operation.size, fill=0))
        self.operation._fill(secret.owner.crypto(), secret.data)
        return NativeCryptoKey(ArcPointer(Key(self.output.info[].copy(), secret^)))


def bits(mut loop: Loop, input: NativeDerivation, key: NativeCryptoKey, length: Int32) -> Pending[List[UInt8]]:
    var size = (Int(length) + 7) // 8
    return loop.work(_Derive(input, key, size, size * 8 - Int(length)))


def derived(mut loop: Loop, input: NativeDerivation, key: NativeCryptoKey, output: NativeSpec) -> Pending[NativeCryptoKey]:
    var size = Int(output.info[].length.value()) // 8
    return loop.work(_DeriveKey(_Derive(input, key, size, 0), output))


def peerInput(peer: NativeCryptoKey) -> NativeDerivation:
    return NativeDerivation(ArcPointer(_Inputs("", [], [], 0, peer)))


def _agreement(lib: OwnedDLHandle, key: NativeCryptoKey, peer: NativeCryptoKey, mut output: List[UInt8]) raises:
    var context = lib.get_function[Int]("EVP_PKEY_CTX_new")
    var close = lib.get_function[NoneType]("EVP_PKEY_CTX_free")
    var start = lib.get_function[Int32]("EVP_PKEY_derive_init")
    var connect = lib.get_function[Int32]("EVP_PKEY_derive_set_peer")
    var agree = lib.get_function[Int32]("EVP_PKEY_derive")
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
        if len(output) > Int(length):
            raise invalid("Agreement output is too short")
        var shared = Secret(List[UInt8](length=Int(length), fill=0))
        clear_errors(lib)
        require_success(lib, agree(ctx, shared.data.unsafe_ptr(), Pointer(to=length)), "Agreement failed")
        if len(output) > Int(length):
            raise invalid("Agreement output is too short")
        for i in range(len(output)):
            output[i] = shared.data[i]
    finally:
        close(ctx)
