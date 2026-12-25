from std.ffi import OwnedDLHandle, RTLD


struct OpenSSL(Defaultable, Movable):
    var _crypto: Optional[OwnedDLHandle]
    var _tls: Optional[OwnedDLHandle]

    def __init__(out self):
        self._crypto = None
        self._tls = None

    def crypto(mut self) raises -> ref[origin_of(self._crypto.value())] OwnedDLHandle:
        if not self._crypto:
            self._crypto = OwnedDLHandle("libcrypto.so.3", RTLD.NOW | RTLD.NODELETE)
        return self._crypto.value()

    def tls(mut self) raises -> ref[origin_of(self._tls.value())] OwnedDLHandle:
        if not self._tls:
            self._tls = OwnedDLHandle("libssl.so.3", RTLD.NOW | RTLD.NODELETE)
        return self._tls.value()


def clear_errors(crypto: OwnedDLHandle) raises:
    var clear = crypto.get_function[NoneType]("ERR_clear_error")
    clear()


def take_error(crypto: OwnedDLHandle) raises -> UInt64:
    var first = crypto.get_function[UInt64]("ERR_get_error")
    var code = first()
    if code != 0:
        clear_errors(crypto)
    return code
