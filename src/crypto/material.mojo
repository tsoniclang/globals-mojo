from std.ffi import OwnedDLHandle
from ..system.openssl import OpenSSL, clear_errors, take_error
from ..system.loader import service as once
from ..system.openssl import Function, crypto_handle


struct _API(Movable):
    var OPENSSL_cleanse: Function[NoneType]
    var EVP_PKEY_free: Function[NoneType]
    var RAND_bytes: Function[Int32]

    def __init__(out self) raises:
        ref crypto = crypto_handle()[]
        self.OPENSSL_cleanse = crypto.get_function[NoneType]("OPENSSL_cleanse")
        self.EVP_PKEY_free = crypto.get_function[NoneType]("EVP_PKEY_free")
        self.RAND_bytes = crypto.get_function[Int32]("RAND_bytes")


def _load_api() raises -> _API:
    return _API()


struct Details(Copyable, Movable):
    var name: String
    var hash: Optional[String]
    var curve: Optional[String]
    var length: Optional[Int32]
    var modulus: Optional[Int32]
    var exponent: Optional[List[UInt8]]
    var kind: String
    var extractable: Bool
    var usages: List[String]

    def __init__(out self, name: String, hash: Optional[String], curve: Optional[String], length: Optional[Int32]):
        self.name = name
        self.hash = hash.copy()
        self.curve = curve.copy()
        self.length = length
        self.modulus = None
        self.exponent = None
        self.kind = ""
        self.extractable = False
        self.usages = []


struct Secret(Movable):
    var data: List[UInt8]
    var owner: OpenSSL
    var release: Function[NoneType]

    def __init__(out self, var data: List[UInt8]) raises:
        ref api = once["crypto_material"](_load_api)[]
        var owner = OpenSSL()
        self.release = api.OPENSSL_cleanse
        self.owner = owner^
        self.data = data^

    def __deinit__(deinit self):
        self._wipe()

    def _wipe(mut self):
        if len(self.data) != 0:
            # OpenSSL cleanses the live buffer before it is discarded.
            self.release(self.data.unsafe_ptr(), len(self.data))


struct PKey(Movable):
    var owner: OpenSSL
    var release: Function[NoneType]
    var address: Int

    def __init__(out self) raises:
        ref api = once["crypto_material"](_load_api)[]
        var owner = OpenSSL()
        self.release = api.EVP_PKEY_free
        self.owner = owner^
        self.address = 0

    def __deinit__(deinit self):
        if self.address != 0:
            self.release(self.address)


struct Key(Movable):
    var info: Details
    var secret: Optional[Secret]
    var asymmetric: Optional[PKey]

    def __init__(out self, var info: Details, var material: Secret):
        self.info = info^
        self.secret = material^
        self.asymmetric = None

    def __init__(out self, var info: Details, var material: PKey):
        self.info = info^
        self.asymmetric = material^
        self.secret = None


def invalid(detail: String) -> Error:
    return Error("ERR_INVALID_ARG_VALUE: " + detail)


def require_success(lib: OwnedDLHandle, status: Int32, detail: String) raises:
    if status != 1:
        _ = take_error(lib)
        raise invalid(detail)


def generate(lib: OwnedDLHandle, data: MutSpan[UInt8, _]) raises:
    ref api = once["crypto_material"](_load_api)[]
    var random = api.RAND_bytes
    if len(data) != 0:
        clear_errors(lib)
        # RAND_bytes needs the address of data for the call.
        require_success(lib, random(data.unsafe_ptr(), Int32(len(data))), "Random generation failed")
