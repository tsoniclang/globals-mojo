from std.ffi import OwnedDLHandle
from ..system.openssl import OpenSSL
from .material import PKey
from .pkey import accept, validate_import, from_der, to_pkcs8, to_spki
from .pkey import generate as generate_pair
from std.memory import ArcPointer
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending, Work
from .handles import NativeCryptoKey
from .material import Details, Key, Secret, generate, invalid


@fieldwise_init
struct NativeSpec(ImplicitlyCopyable, Identifiable):
    var info: ArcPointer[Details]

    def __is__(self, other: Self) -> Bool:
        return self.info is other.info


def nativeSpec(
    name: String, var hash: Optional[String], var curve: Optional[String], length: Optional[Int32]
) -> NativeSpec:
    return NativeSpec(ArcPointer(Details(name, hash, curve, length)))


def nativePolicy(spec: NativeSpec, kind: String, extractable: Bool, var usages: List[String]) -> NativeSpec:
    var info = spec.info[].copy()
    info.kind = kind
    info.extractable = extractable
    info.usages = usages^
    return NativeSpec(ArcPointer(info^))


def keyType(key: NativeCryptoKey) -> String:
    return key.key[].info.kind


def keyExtractable(key: NativeCryptoKey) -> Bool:
    return key.key[].info.extractable


def keyUsages(key: NativeCryptoKey) -> List[String]:
    return key.key[].info.usages.copy()


def keyName(key: NativeCryptoKey) -> String:
    return key.key[].info.name


def keyHash(key: NativeCryptoKey) -> Optional[String]:
    return key.key[].info.hash.copy()


def keyLength(key: NativeCryptoKey) -> Optional[Int32]:
    return key.key[].info.length


def keyModulus(key: NativeCryptoKey) -> Optional[Int32]:
    return key.key[].info.modulus


def keyExponent(key: NativeCryptoKey) -> Optional[List[UInt8]]:
    return key.key[].info.exponent.copy()


def keyCurve(key: NativeCryptoKey) -> Optional[String]:
    return key.key[].info.curve.copy()


@fieldwise_init
struct _Generate(Work):
    comptime Result = NativeCryptoKey
    var info: Details

    def run(deinit self) raises -> NativeCryptoKey:
        var info = self.info^
        var count = Int(info.length.value()) // 8
        var secret = Secret(List[UInt8](length=count, fill=0))
        generate(secret.owner.crypto(), Span(secret.data))
        return NativeCryptoKey(ArcPointer(Key(info^, secret^)))


def generateSecret(mut loop: Loop, spec: NativeSpec) -> Pending[NativeCryptoKey]:
    return loop.work(_Generate(spec.info[].copy()))


def importSecret(mut loop: Loop, spec: NativeSpec, var data: List[UInt8]) raises -> Pending[NativeCryptoKey]:
    var secret = Secret(data^)
    return Pending[NativeCryptoKey](NativeCryptoKey(ArcPointer(Key(spec.info[].copy(), secret^))))


def exportSecret(key: NativeCryptoKey) raises -> Pending[List[UInt8]]:
    if not key.key[].info.extractable:
        raise Error("ERR_INVALID_ACCESS: Key is not extractable")
    return Pending[List[UInt8]](key.key[].secret.value().data.copy())


@fieldwise_init
struct NativePair(ImplicitlyCopyable, Identifiable):
    var public: NativeCryptoKey
    var private: NativeCryptoKey

    def __is__(self, other: Self) -> Bool:
        return self.private is other.private


def publicHandle(pair: NativePair) -> NativeCryptoKey:
    return pair.public


def privateHandle(pair: NativePair) -> NativeCryptoKey:
    return pair.private


@fieldwise_init
struct _GeneratePair(Work):
    comptime Result = NativePair
    var public: NativeSpec
    var private: NativeSpec
    var modulus: Int32
    var exponent: List[UInt8]

    def run(deinit self) raises -> NativePair:
        return self._generate()

    def _generate(self) raises -> NativePair:
        var private = PKey()
        var public = PKey()
        ref lib = private.owner.crypto()
        private.address = generate_pair(lib, self.private.info[], self.modulus, self.exponent)
        var spki = to_spki(lib, private)
        public.address = from_der(lib, spki, False)
        return NativePair(accept(public^, self.public.info[].copy()), accept(private^, self.private.info[].copy()))


def generatePair(
    mut loop: Loop, publicInfo: NativeSpec, privateInfo: NativeSpec, modulus: Int32, var exponent: List[UInt8]
) -> Pending[NativePair]:
    return loop.work(_GeneratePair(publicInfo, privateInfo, modulus, exponent^))


@fieldwise_init
struct _Import(Work):
    comptime Result = NativeCryptoKey
    var spec: NativeSpec
    var encoded: Secret

    def run(deinit self) raises -> NativeCryptoKey:
        var pair = PKey()
        pair.address = from_der(pair.owner.crypto(), self.encoded.data, self.spec.info[].kind == "private")
        validate_import(pair, self.spec.info[])
        return accept(pair^, self.spec.info[].copy())


def importDer(mut loop: Loop, spec: NativeSpec, var data: List[UInt8]) raises -> Pending[NativeCryptoKey]:
    return loop.work(_Import(spec, Secret(data^)))


@fieldwise_init
struct _Export(Work):
    comptime Result = List[UInt8]
    var key: NativeCryptoKey

    def run(deinit self) raises -> List[UInt8]:
        var owner = OpenSSL()
        return self._export(owner.crypto())

    def _export(self, lib: OwnedDLHandle) raises -> List[UInt8]:
        if not self.key.key[].info.extractable:
            raise Error("ERR_INVALID_ACCESS: Key is not extractable")
        if self.key.key[].info.kind == "private":
            return to_pkcs8(lib, self.key.key[].asymmetric.value())
        return to_spki(lib, self.key.key[].asymmetric.value())


def exportDer(mut loop: Loop, key: NativeCryptoKey) -> Pending[List[UInt8]]:
    return loop.work(_Export(key))
