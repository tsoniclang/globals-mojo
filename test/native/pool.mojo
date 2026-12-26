from tsonic_runtime.shared import weakof, upgradeweak
from tsonic_runtime.loop import Loop, now
from src.network.socket import socketOpen, socketClosed, socketClose
from src.fetch.pool import Pool, fetchPool
from src.network.pool import NativePool, takeIdle, saveIdle, idleSocket, clearIdle, makeRoom


def check(found: Bool, message: String) raises:
    if not found:
        raise Error(message)


def check_agents(mut loop: Loop) raises:
    var pool = NativePool(2, 2, 0, False, False)
    var first = socketOpen(4, False)
    var second = socketOpen(4, False)
    var excess = socketOpen(4, False)
    var global_excess = socketOpen(4, False)
    saveIdle(loop, pool, "k", first, None)
    saveIdle(loop, pool, "k", second, None)
    saveIdle(loop, pool, "k", excess, None)
    saveIdle(loop, pool, "other", global_excess, None)
    check(socketClosed(excess) and socketClosed(global_excess), "Agent limits")
    pool.state.block[].value.expire(loop, now() + 60_000_000_000)
    check(not takeIdle(loop, NativePool(2, 2, 0, False, False), "k"), "Agent isolation")
    var taken = takeIdle(loop, pool, "k")
    check(taken and idleSocket(taken.value()) is first, "Agent FIFO")
    makeRoom(loop, pool, 2)
    check(socketClosed(second) and not socketClosed(first), "capacity includes active sockets")
    var third = socketOpen(4, False)
    saveIdle(loop, pool, "k", third, None)
    clearIdle(loop, pool)
    check(socketClosed(third) and not socketClosed(first), "clear idle only")
    socketClose(loop, first)


def check_order(mut loop: Loop) raises:
    var local = Pool()
    var p = fetchPool(local)
    check(p is fetchPool(local), "Fetch pool identity")
    var a1 = socketOpen(4, False)
    var b1 = socketOpen(4, False)
    var a2 = socketOpen(4, False)
    saveIdle(loop, p, "a", a1, None)
    saveIdle(loop, p, "b", b1, None)
    saveIdle(loop, p, "a", a2, None)

    var e1 = takeIdle(loop, p, "a")
    check(Bool(e1), "Bool(e1)")
    var got1 = idleSocket(e1.value())
    check(got1 is a2, "got1 is a2")
    socketClose(loop, got1)
    check(socketClosed(got1), "socketClosed(got1)")

    var e2 = takeIdle(loop, p, "a")
    check(Bool(e2), "Bool(e2)")
    var got2 = idleSocket(e2.value())
    check(got2 is a1, "got2 is a1")
    socketClose(loop, got2)

    var e3 = takeIdle(loop, p, "b")
    check(Bool(e3), "Bool(e3)")
    var got3 = idleSocket(e3.value())
    check(got3 is b1, "got3 is b1")
    socketClose(loop, got3)

    check(not takeIdle(loop, p, "a"), "not takeIdle(loop, p, 'a')")
    check(not takeIdle(loop, p, "b"), "not takeIdle(loop, p, 'b')")


def check_capacity(mut loop: Loop) raises:
    var kp = Pool().idle
    var oldest = socketOpen(4, False)
    saveIdle(loop, kp, "k", oldest, None)
    for _ in range(1, 8):
        saveIdle(loop, kp, "k", socketOpen(4, False), None)
    var newest = socketOpen(4, False)
    saveIdle(loop, kp, "k", newest, None)
    check(socketClosed(oldest), "socketClosed(oldest)")
    check(not socketClosed(newest), "not socketClosed(newest)")
    kp.state.block[].value.expire(loop, now() + 5_000_000_000)
    check(socketClosed(newest), "socketClosed(newest)")

    var big = Pool().idle
    var first = socketOpen(4, False)
    saveIdle(loop, big, "k0", first, None)
    for i in range(1, 64):
        saveIdle(loop, big, "k" + String(i), socketOpen(4, False), None)
    var last = socketOpen(4, False)
    saveIdle(loop, big, "k64", last, None)
    check(socketClosed(first), "socketClosed(first)")
    check(not socketClosed(last), "not socketClosed(last)")
    big.state.block[].value.expire(loop, now() + 5_000_000_000)
    check(socketClosed(last), "socketClosed(last)")


def dropped(mut loop: Loop) raises:
    var pool = NativePool(1, 1, 60_000_000_000, True, False)
    var observer = weakof(pool.state)
    saveIdle(loop, pool, "idle", socketOpen(4, False), None)
    _ = pool^
    check(not upgradeweak(observer), "expiry timer retained the last pool owner")


def main() raises:
    var at_exit = socketOpen(4, False)
    var loop = Loop()
    var state = Pool().idle
    try:
        check_agents(loop)
        check_order(loop)
        check_capacity(loop)
        dropped(loop)
        var t = socketOpen(4, False)
        saveIdle(loop, state, "t", t, None)
        state.state.block[].value.expire(loop, now())
        check(not socketClosed(t), "not socketClosed(t)")
        state.state.block[].value.expire(loop, now() + 5_000_000_000)
        check(socketClosed(t), "socketClosed(t)")
        check(not takeIdle(loop, state, "t"), "not takeIdle(loop, state, 't')")
        saveIdle(loop, state, "end", at_exit, None)
    finally:
        try:
            loop^.end()
        except problem:
            raise Error(problem.text)
    check(not state.state.block[].value.entries, "idle store not cleared at loop shutdown")
    check(socketClosed(at_exit), "loop shutdown left an idle socket open")
