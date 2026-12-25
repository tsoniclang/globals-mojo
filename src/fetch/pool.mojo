# Idle pairs for Fetch. Only network/connection may detach or restore the transport.
from std.memory import ArcPointer
from tsonic_runtime.fault import Failure
from tsonic_runtime.loop import Handler, Loop, now
from ..network.socket import NativeSocket, socketClose
from ..network.tls import NativeSession

comptime _LIFETIME = UInt64(4_000_000_000)


@fieldwise_init
struct NativeIdle(ImplicitlyCopyable, Identifiable):
    var socket: NativeSocket
    var session: Optional[NativeSession]

    def __is__(self, other: Self) -> Bool:
        return self.socket is other.socket


@fieldwise_init
struct _Entry(Movable):
    var key: String
    var pair: NativeIdle
    var deadline: UInt64


struct _Idle(Defaultable, Movable):
    var entries: List[_Entry]
    var armed: Bool

    def __init__(out self):
        self.entries = []
        self.armed = False

    def remove(mut self, mut loop: Loop, index: Int):
        var old = self.entries.pop(index)
        socketClose(loop, old.pair.socket)

    def expire(mut self, mut loop: Loop, time: UInt64):
        while self.entries and self.entries[0].deadline <= time:
            self.remove(loop, 0)


@fieldwise_init
struct _Expiry(Handler, not Deinitable):
    var state: ArcPointer[_Idle]

    def call(mut self, mut loop: Loop) raises Failure -> Optional[UInt64]:
        ref state = self.state[]
        var time = now()
        state.expire(loop, time)
        if state.entries:
            return state.entries[0].deadline - time
        state.armed = False
        return None

    def end(deinit self, mut loop: Loop) raises Failure:
        while self.state[].entries:
            self.state[].remove(loop, len(self.state[].entries) - 1)


struct Pool(Defaultable, Movable):
    var state: ArcPointer[_Idle]

    def __init__(out self):
        self.state = ArcPointer(_Idle())


def takeIdle(mut loop: Loop, mut pool: Pool, key: String) -> Optional[NativeIdle]:
    ref state = pool.state[]
    state.expire(loop, now())
    for i in range(len(state.entries) - 1, -1, -1):
        if state.entries[i].key == key:
            var entry = state.entries.pop(i)
            return entry.pair
    return None


def saveIdle(mut loop: Loop, mut pool: Pool, key: String, socket: NativeSocket, var session: Optional[NativeSession]):
    ref state = pool.state[]
    var time = now()
    state.expire(loop, time)
    var count = 0
    for i in range(len(state.entries) - 1, -1, -1):
        if state.entries[i].key == key:
            count += 1
            if count == 8:
                state.remove(loop, i)
                break
    if len(state.entries) == 64:
        state.remove(loop, 0)
    state.entries.append(_Entry(key, NativeIdle(socket, session^), time + _LIFETIME))
    if not state.armed:
        state.armed = True
        _ = loop.call(_LIFETIME, _Expiry(pool.state))


def idleSocket(pair: NativeIdle) -> NativeSocket:
    return pair.socket


def idleSession(pair: NativeIdle) -> Optional[NativeSession]:
    return pair.session
