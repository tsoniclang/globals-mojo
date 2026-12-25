from src.network.address import (
    NativeAddress, addressFamily, addressPort, addressScope, addressText,
    numericAddress, resolveHost, resolveService, scopeIndex, unixAddress
)
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending


def check(value: Bool, subject: String) raises:
    if not value:
        raise Error(subject)


def finish[T: Deinitable & Movable](mut loop: Loop, var pending: Pending[T]) raises -> T:
    try:
        return loop.finish(pending^, "socket.mojo")
    except problem:
        raise Error(problem.text)


def addresses(mut loop: Loop) raises:
    var v4 = numericAddress("127.0.0.1", 80, 0).value().copy()
    check(addressText(v4) == "127.0.0.1" and addressFamily(v4) == 4, "IPv4")
    var zone = scopeIndex("lo")
    var v6 = numericAddress("fe80::1", 65535, zone).value().copy()
    check(addressText(v6) == "fe80::1" and addressFamily(v6) == 6, "IPv6")
    check(addressScope(v6) == zone and addressPort(v6) == 65535, "scope and port")
    check(not numericAddress("127.1", 0, 0) and not numericAddress("::g", 0, 0), "invalid IP")
    check(addressText(unixAddress("/tmp/name")) == "/tmp/name", "Unix file")
    check(addressText(unixAddress("\0abstract")) == "\0abstract", "Unix abstract")
    try:
        _ = unixAddress("/tmp/abc\0def")
        raise Error("NUL accepted")
    except problem:
        check(String(problem).startswith("ERR_INVALID_ARG_VALUE"), "NUL rejected")
    var pending = resolveHost(loop, "localhost", 8123, 4, False, 0)
    var found = finish(loop, pending^)
    check(len(found) > 0, "localhost")
    for address in found:
        check(addressFamily(address) == 4 and addressPort(address) == 8123, "resolver hints")
    var reverse = resolveService(loop, v4)
    var result = finish(loop, reverse^)
    check(result[0] != "" and result[1] == "http", "service")
    var invalid = resolveHost(loop, "not numeric", 443, 4, False, 4)
    try:
        _ = finish(loop, invalid^)
        raise Error("AI_NUMERICHOST ignored")
    except problem:
        check(String(problem).startswith("EAI_NONAME"), "resolver code")
    resolveHost(loop, "localhost", 80, 0, False, 0).close(loop)


def main() raises:
    var loop = Loop()
    try:
        addresses(loop)
        check(loop.waiting == 0, "leaked wait")
    finally:
        try:
            loop^.end()
        except problem:
            raise Error(problem.text)
