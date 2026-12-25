from std.ffi import OwnedDLHandle
from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..network.openssl import OpenSSL, clear_errors, take_error
from .handles import NativeSubtleCrypto
from .material import generate


def nativeSubtle() -> NativeSubtleCrypto:
    return NativeSubtleCrypto(ArcPointer(UInt8(0)))


def fillRandom(bytes: MutSpan[UInt8, _]) raises:
    var state = OpenSSL()
    generate(state.crypto(), bytes)


@fieldwise_init
struct _Digest(Work):
    comptime Result = List[UInt8]
    var name: String
    var data: List[UInt8]

    def run(deinit self) raises -> List[UInt8]:
        var owner = OpenSSL()
        return self._digest(owner.crypto())

    def _digest(self, lib: OwnedDLHandle) raises -> List[UInt8]:
        var hash = lib.get_function[Int32]("EVP_Q_digest")
        var output = List[UInt8](length=64, fill=0)
        var size = UInt(0)
        var name = self.name + "\0"
        clear_errors(lib)
        if hash(Int(0), name.as_bytes().unsafe_ptr(), Int(0), self.data.unsafe_ptr(),
                len(self.data), output.unsafe_ptr(), Pointer(to=size)) != 1:
            _ = take_error(lib)
            raise Error("ERR_INVALID_ARG_VALUE: Digest failed")
        output.resize(Int(size), 0)
        return output^


def digestBytes(mut loop: Loop, algorithm: String, var data: List[UInt8]) -> Pending[List[UInt8]]:
    return loop.work(_Digest(algorithm, data^))
