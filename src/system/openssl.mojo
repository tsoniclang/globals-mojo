from std.ffi import OwnedDLHandle, RTLD
from std.sys import size_of
from .libraries import CRYPTO, SSL
from .loader import service


comptime OPENSSL_INIT_NO_ATEXIT = UInt64(0x00080000)


def load_crypto() raises -> OwnedDLHandle:
    var library = OwnedDLHandle(CRYPTO, RTLD.NOW | RTLD.NODELETE)
    # Workers may still be running when the program returns.
    var initialize = library.get_function[Int32]("OPENSSL_init_crypto")
    if initialize(OPENSSL_INIT_NO_ATEXIT, Int(0)) != 1:
        raise Error(String(CRYPTO, ": OPENSSL_init_crypto failed"))
    return library^


comptime Handle = Pointer[OwnedDLHandle, ImmUntrackedOrigin]


def crypto_handle() raises -> Handle:
    return service["crypto"](load_crypto)


def _open_tls() raises -> OwnedDLHandle:
    _ = crypto_handle()
    return OwnedDLHandle(SSL, RTLD.NOW | RTLD.NODELETE)


struct OpenSSL(Defaultable, Movable):
    var _crypto: Optional[Handle]
    var _tls: Optional[Handle]

    def __init__(out self):
        self._crypto = None
        self._tls = None

    def crypto(mut self) raises -> ref[ImmUntrackedOrigin] OwnedDLHandle:
        if not self._crypto:
            self._crypto = crypto_handle()
        return self._crypto.value()[]

    def tls(mut self) raises -> ref[ImmUntrackedOrigin] OwnedDLHandle:
        if not self._tls:
            _ = self.crypto()
            self._tls = ssl_handle()
        return self._tls.value()[]


def ssl_handle() raises -> Handle:
    return service["ssl"](_open_tls)


comptime Function[R: TrivialRegisterPassable] = type_of(crypto_handle()[].get_function[R](""))


struct _Errors(Movable):
    var clear: Function[NoneType]
    var first: Function[UInt64]

    def __init__(out self) raises:
        ref lib = crypto_handle()[]
        self.clear = lib.get_function[NoneType]("ERR_clear_error")
        self.first = lib.get_function[UInt64]("ERR_get_error")


def _errors() raises -> _Errors:
    return _Errors()


def clear_errors(crypto: OwnedDLHandle) raises:
    service["errors"](_errors)[].clear()


def take_error(crypto: OwnedDLHandle) raises -> UInt64:
    ref errors = service["errors"](_errors)[]
    var code = errors.first()
    if code != 0:
        errors.clear()
    return code


def symbol[F: TrivialRegisterPassable](library: OwnedDLHandle, name: String) raises -> F:
    # Both supported hosts use the same representation for dlsym and a thin C function.
    # The caller retains library through the last call, including deinitialization.
    comptime assert size_of[F]() == size_of[Int]()
    var address = library.get_symbol[NoneType](name)
    if not address:
        raise Error("Missing OpenSSL 3 symbol " + name)
    var value = address.value()
    # The symbol's declared OpenSSL signature determines the function type.
    return Pointer(to=value).unsafe_bitcast[F]()[]


comptime _Input = Pointer[UInt8, ImmUnsafeAnyOrigin]
comptime _Output = Pointer[UInt8, MutUnsafeAnyOrigin]


# Resolve these two for an independent worker too, without preparing the stream operations.
struct DigestNames(Movable):
    var clear: def() thin abi(.c)
    var lookup: def(_Input) thin abi(.c) -> Int

    def __init__(out self, lib: OwnedDLHandle) raises:
        self.clear = symbol[def() thin abi(.c)](lib, "ERR_clear_error")
        self.lookup = symbol[def(_Input) thin abi(.c) -> Int](lib, "EVP_get_digestbyname")

    def find(self, label: ImmSpan[UInt8, _]) -> Int:
        # The system call needs the address of label for the call.
        return self.lookup(label.unsafe_ptr())


# OSSL_PARAM in openssl/core.h on both supported ABIs.
@fieldwise_init
struct Parameter(TrivialRegisterPassable):
    var key: Int
    var kind: UInt32
    var data: Int
    var size: UInt
    var returned: UInt


comptime _Parameters = Pointer[Parameter, MutUnsafeAnyOrigin]
comptime _HashLength = Pointer[UInt32, MutUnsafeAnyOrigin]
comptime _MacLength = Pointer[UInt, MutUnsafeAnyOrigin]


struct DigestCalls(Movable):
    var library: Handle
    var names: DigestNames
    var allocate: def() thin abi(.c) -> Int
    var release: def(Int) thin abi(.c)
    var duplicate: def(Int, Int) thin abi(.c) -> Int32
    var start: def(Int, Int, Int) thin abi(.c) -> Int32
    var update: def(Int, _Input, Int) thin abi(.c) -> Int32
    var finish: def(Int, _Output, _HashLength) thin abi(.c) -> Int32
    var mac_fetch: def(Int, _Input, Int) thin abi(.c) -> Int
    var mac_free: def(Int) thin abi(.c)
    var mac_create: def(Int) thin abi(.c) -> Int
    var mac_release: def(Int) thin abi(.c)
    var mac_init: def(Int, _Input, Int, _Parameters) thin abi(.c) -> Int32
    var mac_update: def(Int, _Input, Int) thin abi(.c) -> Int32
    var mac_final: def(Int, _Output, _MacLength, Int) thin abi(.c) -> Int32

    def __init__(out self) raises:
        self.library = crypto_handle()
        ref lib = self.library[]
        self.names = DigestNames(lib)
        self.allocate = symbol[def() thin abi(.c) -> Int](lib, "EVP_MD_CTX_new")
        self.release = symbol[def(Int) thin abi(.c)](lib, "EVP_MD_CTX_free")
        self.duplicate = symbol[def(Int, Int) thin abi(.c) -> Int32](lib, "EVP_MD_CTX_copy_ex")
        self.start = symbol[def(Int, Int, Int) thin abi(.c) -> Int32](lib, "EVP_DigestInit_ex")
        self.update = symbol[def(Int, _Input, Int) thin abi(.c) -> Int32](lib, "EVP_DigestUpdate")
        self.finish = symbol[def(Int, _Output, _HashLength) thin abi(.c) -> Int32](lib, "EVP_DigestFinal_ex")
        self.mac_fetch = symbol[def(Int, _Input, Int) thin abi(.c) -> Int](lib, "EVP_MAC_fetch")
        self.mac_free = symbol[def(Int) thin abi(.c)](lib, "EVP_MAC_free")
        self.mac_create = symbol[def(Int) thin abi(.c) -> Int](lib, "EVP_MAC_CTX_new")
        self.mac_release = symbol[def(Int) thin abi(.c)](lib, "EVP_MAC_CTX_free")
        self.mac_init = symbol[def(Int, _Input, Int, _Parameters) thin abi(.c) -> Int32](lib, "EVP_MAC_init")
        self.mac_update = symbol[def(Int, _Input, Int) thin abi(.c) -> Int32](lib, "EVP_MAC_update")
        self.mac_final = symbol[def(Int, _Output, _MacLength, Int) thin abi(.c) -> Int32](lib, "EVP_MAC_final")


def _digests() raises -> DigestCalls:
    return DigestCalls()


def digests() raises -> Pointer[DigestCalls, ImmUntrackedOrigin]:
    return service["digests"](_digests)


struct Digest(Movable):
    var hash: type_of(crypto_handle()[].get_function[Int32](""))
    var clear: type_of(crypto_handle()[].get_function[NoneType](""))
    var error: type_of(crypto_handle()[].get_function[UInt64](""))

    def __init__(out self) raises:
        ref lib = crypto_handle()[]
        self.hash = lib.get_function[Int32]("EVP_Q_digest")
        self.clear = lib.get_function[NoneType]("ERR_clear_error")
        self.error = lib.get_function[UInt64]("ERR_get_error")


def digest_calls() raises -> Digest:
    return Digest()
