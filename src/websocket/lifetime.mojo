from tsonic_runtime.loop import Loop
from ..timers.handles import Delivery, NativeTimer, Tick


def launch[F: Tick, //](mut loop: Loop, var callback: F) -> NativeTimer:
    var handle = NativeTimer(0)
    handle.state[].token = loop.register(Delivery[F](callback^))
    handle.refresh(loop)
    return handle^
