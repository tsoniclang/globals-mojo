from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from ..network.openssl import OpenSSL
from .handles import NativeSubtleCrypto
from .material import generate
from .functions import digest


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
        return digest(owner.crypto(), self.name, Span(self.data))


def digestBytes(mut loop: Loop, algorithm: String, var data: List[UInt8]) -> Pending[List[UInt8]]:
    return loop.work(_Digest(algorithm, data^))
