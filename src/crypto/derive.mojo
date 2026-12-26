from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..system.openssl import OpenSSL, clear_errors, take_error
from .derivation import agreement, Derivation
from .handles import NativeCryptoKey
from .keys import NativeSpec
from .material import Key, Secret, invalid
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var EVP_get_digestbyname: Function[Int]
    var OPENSSL_cleanse: Function[NoneType]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.EVP_get_digestbyname = crypto.get_function[Int]("EVP_get_digestbyname")
        self.OPENSSL_cleanse = crypto.get_function[NoneType]("OPENSSL_cleanse")


def _load_api() raises -> _API:
    return _API()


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


def _hash(lib: OwnedDLHandle, name: String) raises -> Int:
    ref api = once["crypto_derive"](_load_api)[]
    var lookup = api.EVP_get_digestbyname
    var label = name.replace("-", "") + "\0"
    clear_errors(lib)
    # EVP_get_digestbyname needs the address of label for the call.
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
        ref api = once["crypto_derive"](_load_api)[]
        var owner = OpenSSL()
        var data = List[UInt8](length=self.size, fill=0)
        ref lib = owner.crypto()
        var wipe = api.OPENSSL_cleanse
        try:
            self._fill(lib, data)
        except error:
            # OPENSSL_cleanse needs the address of data for the call.
            wipe(data.unsafe_ptr(), len(data))
            raise error^
        if self.excess:
            data[self.size - 1] &= UInt8(255 << self.excess)
        return data^

    def _fill(self, lib: OwnedDLHandle, mut output: List[UInt8]) raises:
        ref params = self.parameters.input[]
        if params.peer:
            var shared = agreement(lib, self.key, params.peer.value())
            if len(output) > len(shared.data):
                raise invalid("Agreement output is too short")
            for i in range(len(output)):
                output[i] = shared.data[i]
            return
        var derivation = Derivation(_hash(lib, params.hash))
        ref data = self.key.key[].secret.value().data
        if self.key.key[].info.name == "HKDF":
            derivation.hkdf(lib, Span(data), Span(params.salt), Span(params.info), output)
        else:
            derivation.pbkdf(lib, Span(data), Span(params.salt), params.iterations, output)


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
