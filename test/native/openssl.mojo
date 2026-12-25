from src.network.openssl import OpenSSL, clear_errors, take_error, symbol
from std.ffi import OwnedDLHandle


def verify_optional_fields() raises:
    var tls_owner = OpenSSL()
    verify_tls_method(tls_owner.tls())
    if not tls_owner._tls:
        raise Error("tls() did not populate _tls")
    if not tls_owner._crypto:
        raise Error("tls() did not initialize _crypto")
    verify_tls_method(tls_owner.tls())

    var crypto_owner = OpenSSL()
    if Bool(crypto_owner._crypto) or Bool(crypto_owner._tls):
        raise Error("fresh OpenSSL object has non-empty optional fields")

    verify_library_symbols(crypto_owner.crypto())
    if not crypto_owner._crypto:
        raise Error("crypto() did not populate _crypto")
    if crypto_owner._tls:
        raise Error("crypto() populated _tls")
    verify_library_symbols(crypto_owner.crypto())


def verify_library_symbols(library: OwnedDLHandle) raises:
    comptime Version = def() thin abi(.c) -> UInt32
    var version_major = symbol[Version](library, "OPENSSL_version_major")
    if version_major() != 3:
        raise Error("expected OpenSSL major version 3")

    var threw = False
    try:
        _ = symbol[Version](library, "tsonic_missing_symbol")
    except e:
        threw = True
        if "tsonic_missing_symbol" not in String(e):
            raise Error("missing symbol error message mismatch")
    if not threw:
        raise Error("missing symbol lookup did not throw")


def verify_tls_method(library: OwnedDLHandle) raises:
    var tls_method = library.get_function[Int]("TLS_method")
    if tls_method() == 0:
        raise Error("TLS_method returned null")


def verify_error_queue(library: OwnedDLHandle) raises:
    var fetch = library.get_function[Int]("EVP_MD_fetch")
    var digest_name = String("not-an-actual-digest\0")

    clear_errors(library)
    if fetch(Int(0), digest_name.as_bytes().unsafe_ptr(), Int(0)) != 0:
        raise Error("EVP_MD_fetch unexpectedly succeeded for invalid digest")
    var first_error: UInt64 = take_error(library)
    if first_error == 0:
        raise Error("take_error did not return a queued error")
    if take_error(library) != 0:
        raise Error("take_error did not return zero for an empty queue")

    clear_errors(library)
    if fetch(Int(0), digest_name.as_bytes().unsafe_ptr(), Int(0)) != 0:
        raise Error("EVP_MD_fetch unexpectedly succeeded on retry")
    clear_errors(library)
    if take_error(library) != 0:
        raise Error("clear_errors did not clear the error queue")


def main() raises:
    verify_optional_fields()

    var crypto_owner = OpenSSL()
    verify_error_queue(crypto_owner.crypto())
