from std.ffi import external_call
from std.sys.info import CompilationTarget
from src.network.socket import (
    StreamBuffer, NativeSocket, socketOpen, socketClosed, socketClose, socketBind, socketName, socketListen,
    socketAccept, socketStart, socketConnected, socketReadable, socketWritable, socketRead,
    socketWrite, socketIdle, socketEnd, socketKeepAlive, socketNoDelay, socketReuse, socketOnlyV6, socketReset,
    socketTTL, socketFlag, socketMembership, socketDisconnect, socketReceive, socketSend,
    packetAddress, packetData, socketSetBuffer, socketGetBuffer
)
from src.network.address import (
    NativeAddress, addressFamily, addressPort, addressScope, addressText,
    numericAddress, resolveHost, resolveService, scopeIndex, unixAddress
)
from tsonic_runtime.loop import Loop, state
from std.atomic import Atomic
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
    var zone = scopeIndex("lo" if CompilationTarget.is_linux() else "lo0")
    var v6 = numericAddress("fe80::1", 65535, zone).value().copy()
    check(addressText(v6) == "fe80::1" and addressFamily(v6) == 6, "IPv6")
    check(addressScope(v6) == zone and addressPort(v6) == 65535, "scope and port")
    check(not numericAddress("127.1", 0, 0) and not numericAddress("::g", 0, 0), "invalid IP")
    check(addressText(unixAddress("/tmp/name")) == "/tmp/name", "Unix file")
    comptime if CompilationTarget.is_linux():
        check(addressText(unixAddress("\0abstract")) == "\0abstract", "Unix abstract")
    else:
        try:
            _ = unixAddress("\0abstract")
            raise Error("abstract address accepted")
        except problem:
            check(String(problem).startswith("EAFNOSUPPORT"), "no abstract namespace")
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
        check(String(problem).startswith("ENOTFOUND:"), "resolver code")
    resolveHost(loop, "localhost", 80, 0, False, 0).close(loop)


def start(mut loop: Loop, sock: NativeSocket, address: NativeAddress) raises:
    if not socketStart(sock, address):
        var pending = socketWritable(loop, sock)
        finish(loop, pending^)
        socketConnected(sock)


def server(address: NativeAddress) raises -> NativeSocket:
    var listener = socketOpen(addressFamily(address), False)
    if addressFamily(address) == 6:
        socketOnlyV6(listener, True)
    if addressFamily(address) != 0:
        socketReuse(listener, False)
    socketBind(listener, address)
    socketListen(listener, 16)
    check(not socketAccept(listener), "empty listener")
    return listener


def accept_peer(mut loop: Loop, listener: NativeSocket) raises -> NativeSocket:
    var peer = socketAccept(listener)
    while not peer:
        var pending = socketReadable(loop, listener)
        finish(loop, pending^)
        peer = socketAccept(listener)
    return peer.take()


def tcp(mut loop: Loop, address: NativeAddress) raises:
    var listener = server(address)
    var client = socketOpen(addressFamily(address), False)
    var bound = socketName(listener, False)
    start(loop, client, bound)
    var peer = accept_peer(loop, listener)
    check(addressPort(socketName(client, True)) == addressPort(bound), "peer port")
    socketClose(loop, listener)
    socketClose(loop, listener)
    if addressFamily(address) != 0:
        socketKeepAlive(client, True, 1200)
        socketNoDelay(peer, True)
    check(socketIdle(peer) and not socketRead(state[StreamBuffer](loop, 0)[], peer, 1), "would block")
    var pending = socketReadable(loop, peer)
    var bytes = Array[UInt8, 4](fill=37)
    try:
        check(socketWrite(client, Span(bytes), 1) == 3, "partial span")
    except error:
        pending^.close(loop)
        raise error^
    finish(loop, pending^)
    check(not socketIdle(peer), "peek sees data")
    var got = socketRead(state[StreamBuffer](loop, 0)[], peer, 8)
    check(got and len(got.value()) == 3 and got.value()[0] == 37, "transfer")
    socketEnd(client)
    var ending = socketReadable(loop, peer)
    finish(loop, ending^)
    check(not socketIdle(peer), "peek sees EOF")
    check(len(socketRead(state[StreamBuffer](loop, 0)[], peer, 8).value()) == 0, "half close")
    check(socketWrite(peer, Span(bytes), 0) == 4, "opposite direction")
    var reply = socketReadable(loop, client)
    finish(loop, reply^)
    check(len(socketRead(state[StreamBuffer](loop, 0)[], client, 8).value()) == 4, "reply")
    socketClose(loop, peer)
    check(not socketIdle(peer), "closed socket")
    socketClose(loop, client)


def shortReads(mut loop: Loop) raises:
    var address: NativeAddress
    comptime if CompilationTarget.is_linux():
        address = unixAddress(String("\0kept-", external_call["gettid", Int32]()))
    else:
        address = unixAddress(String("kept-", external_call["pthread_self", UInt64]()))
    var listener = server(address)
    var client = socketOpen(0, False)
    start(loop, client, address)
    var peer = accept_peer(loop, listener)
    var data = Array[UInt8, 10](fill=37)
    var kept = List[List[UInt8]]()
    var storage = state[StreamBuffer](loop, 0)
    check(not socketRead(storage[], peer, 65536), "empty read queue")
    var first = Int(storage[].data.unsafe_ptr())
    for _ in range(10000):
        check(socketWrite(client, Span(data), 0) == 10, "ten-byte message")
        var got = socketRead(state[StreamBuffer](loop, 0)[], peer, 65536)
        check(got and len(got.value()) == 10, "short socket read")
        check(Int(storage[].data.unsafe_ptr()) == first, "same allocation after short read")
        kept.append(got.take())
    var total = 0
    for part in kept:
        total += part.capacity()
        check(part[9] == 37, "kept data")
    check(not socketRead(storage[], peer, 65536), "would block again")
    check(Int(storage[].data.unsafe_ptr()) == first, "same allocation after EAGAIN")
    check(not socketRead(storage[], peer, 65537), "oversize would block")
    check(storage[].data.capacity() == 65536, "only bounded storage retained")
    check(not socketRead(storage[], peer, 10), "empty before full read")
    var next = Int(storage[].data.unsafe_ptr())
    check(socketWrite(client, Span(data), 0) == 10, "one full message")
    var full = socketRead(storage[], peer, 10)
    check(Int(full.value().unsafe_ptr()) == next and storage[].data.capacity() == 0, "transferred full buffer")
    check(not socketRead(storage[], peer, 10), "next read allocates again")
    check(Int(storage[].data.unsafe_ptr()) != next and full.value()[9] == 37, "caller still owns bytes")
    check(total == 100000, String("short-read capacity: ", total))
    socketClose(loop, peer)
    socketClose(loop, client)
    socketClose(loop, listener)


def refusal(mut loop: Loop) raises:
    var addr = numericAddress("127.0.0.1", 0, 0).value().copy()
    var bound = socketOpen(4, False)
    socketBind(bound, addr)
    var target = socketName(bound, False)
    # Darwin leaves a connection to a bound, non-listening socket pending. Use a closed port.
    socketClose(loop, bound)
    var client = socketOpen(4, False)
    try:
        start(loop, client, target)
        raise Error("unexpected connect")
    except problem:
        check(String(problem).startswith("ECONNREFUSED"), "connect SO_ERROR")
    socketClose(loop, client)


def interruption(mut loop: Loop) raises:
    var addr = numericAddress("127.0.0.1", 0, 0).value().copy()
    var listener = server(addr)
    var client = socketOpen(4, False)
    start(loop, client, socketName(listener, False))
    var peer = accept_peer(loop, listener)
    var bytes = List[UInt8](length=1024 * 1024, fill=8)
    var short = False
    while True:
        var count = socketWrite(client, Span(bytes), 0)
        if count == 0:
            break
        short |= Int(count) < len(bytes)
    check(short, "short write")
    var fd = client.descriptor()
    var read = socketReadable(loop, client)
    var write: Pending[NoneType]
    try:
        write = socketWritable(loop, client)
    except error:
        read^.close(loop)
        raise error^
    var next: NativeSocket
    try:
        socketReset(client)
        socketClose(loop, client)
        next = socketOpen(4, False)
        check(socketClosed(client) and next.descriptor() == fd, "descriptor reuse")
    except error:
        read^.close(loop)
        write^.close(loop)
        raise error^
    try:
        finish(loop, read^)
    except error:
        write^.close(loop)
        raise error^
    finish(loop, write^)
    try:
        _ = socketRead(state[StreamBuffer](loop, 0)[], client, 1)
        raise Error("closed descriptor")
    except problem:
        check(String(problem).startswith("EBADF"), "old aliases")
    socketClose(loop, peer)
    socketClose(loop, next)
    socketClose(loop, listener)


def invalidTTL(sender: NativeSocket, ttl: UInt32, multicast: Bool) raises:
    try:
        socketTTL(sender, ttl, multicast)
        raise Error("invalid TTL accepted")
    except problem:
        check(String(problem).startswith("EINVAL:"), "TTL out of range")


def mismatchedInterface(receiver: NativeSocket, ipv4: Bool) raises:
    var group = numericAddress("239.255.0.1" if ipv4 else "ff02::1", 0, 0).value().copy()
    var other = numericAddress("::1" if ipv4 else "127.0.0.1", 0, 0).value().copy()
    for add in [True, False]:
        try:
            socketMembership(receiver, group, other, add)
            raise Error("mismatched multicast interface accepted")
        except problem:
            check(String(problem).startswith("EINVAL:"), "multicast interface family")


def datagram(mut loop: Loop, address: NativeAddress) raises:
    var sender = socketOpen(addressFamily(address), True)
    var receiver = socketOpen(addressFamily(address), True)
    socketBind(receiver, address)
    socketBind(sender, address)
    socketSetBuffer(sender, True, 65536)
    socketSetBuffer(receiver, False, 65536)
    check(socketGetBuffer(sender, True) > 0, "send buffer")
    check(socketGetBuffer(receiver, False) > 0, "receive buffer")
    socketTTL(sender, 1, False)
    socketTTL(sender, 255, False)
    socketTTL(sender, 0, True)
    socketTTL(sender, 255, True)
    invalidTTL(sender, 0, False)
    invalidTTL(sender, 256, False)
    invalidTTL(sender, 256, True)
    socketTTL(sender, 1, True)
    socketFlag(sender, False, True)
    socketFlag(sender, True, False)
    mismatchedInterface(receiver, addressFamily(address) == 4)
    if addressFamily(address) == 4:
        var group = numericAddress("239.255.0.1", 0, 0).value().copy()
        socketMembership(receiver, group, address, True)
        socketMembership(receiver, group, address, False)
    var buffer = state[StreamBuffer](loop, 0)
    check(not socketReceive(buffer[], receiver), "empty datagram queue")
    var storage = Int(buffer[].data.unsafe_ptr())
    var addr = socketName(receiver, False)
    var data = Array[UInt8, 3](fill=37)
    check(socketSend(sender, Span(data)[:0], addr), "send empty packet")
    start(loop, sender, addr)
    check(socketSend(sender, Span(data), None), "send connected")
    var wait = socketReadable(loop, receiver)
    finish(loop, wait^)
    var empty = socketReceive(buffer[], receiver).value().copy()
    check(addressPort(packetAddress(empty)) == addressPort(socketName(sender, False)), "datagram source")
    check(len(packetData(empty)) == 0, "empty datagram received")
    var packet = socketReceive(buffer[], receiver).value().copy()
    var bytes = packetData(packet)
    check(len(bytes) == 3 and bytes[2] == 37, "datagram payload")
    check(not socketReceive(buffer[], receiver), "boundary")
    check(Int(buffer[].data.unsafe_ptr()) == storage, "one persistent receive buffer")
    check(bytes.capacity() == 3, "exact packet size")
    socketDisconnect(sender)
    socketClose(loop, sender)
    socketClose(loop, receiver)


def pathOwnership(mut loop: Loop) raises:
    var path = String("socket-test-", external_call["getpid", Int32]())
    var name = path + "\0"
    var addr = unixAddress(path)
    var listener = server(addr)
    try:
        _ = server(addr)
        raise Error("second bind permitted")
    except problem:
        check(String(problem).startswith("EADDRINUSE"), "bound")
    check(external_call["unlink", Int32](name.as_bytes().unsafe_ptr()) == 0, "bound path retained")
    var second = server(addr)
    socketClose(loop, listener)
    check(external_call["access", Int32](name.as_bytes().unsafe_ptr(), Int32(0)) == 0, "replacement")
    socketClose(loop, second)
    check(external_call["access", Int32](name.as_bytes().unsafe_ptr(), Int32(0)) != 0, "released path")


comptime Context = Pointer[NoneType, MutUnsafeAnyOrigin]


def worker(context: Context) abi(.c) -> Context:
    var ready = context.unsafe_bitcast[Atomic[Int64]]()
    var loop = Loop()
    ready[].store(1)
    try:
        try:
            shortReads(loop)
        finally:
            try:
                loop^.end()
            except problem:
                raise Error(problem.text)
        ready[].store(2)
    except:
        ready[].store(-1)
    return context


def concurrentReads(mut loop: Loop) raises:
    var ready = Atomic[Int64](0)
    var context = Pointer(to=ready).unsafe_bitcast[NoneType]().unsafe_origin_cast[MutUnsafeAnyOrigin]()
    var thread = UInt64(0)
    check(external_call["pthread_create", Int32](Pointer(to=thread), Int(0), worker, context) == 0, "worker")
    try:
        while ready.load() == 0:
            pass
        shortReads(loop)
    finally:
        check(external_call["pthread_join", Int32](thread, Int(0)) == 0, "joined")
    check(ready.load() == 2, "worker loop read and released its own storage")


def main() raises:
    var loop = Loop()
    try:
        addresses(loop)
        tcp(loop, numericAddress("127.0.0.1", 0, 0).value().copy())
        tcp(loop, numericAddress("::1", 0, 0).value().copy())
        comptime prefix = "\0client-test-" if CompilationTarget.is_linux() else "client-test-"
        tcp(loop, unixAddress(String(prefix, external_call["getpid", Int32]())))
        datagram(loop, numericAddress("127.0.0.1", 0, 0).value().copy())
        datagram(loop, numericAddress("::1", 0, 0).value().copy())
        pathOwnership(loop)
        refusal(loop)
        interruption(loop)
        concurrentReads(loop)
        check(loop.waiting == 0, "leaked wait")
    finally:
        try:
            loop^.end()
        except problem:
            raise Error(problem.text)
