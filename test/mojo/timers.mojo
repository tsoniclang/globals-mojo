from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending


def sleep(mut loop: Loop, ms: UInt32) -> Pending[NoneType]:
    return loop.sleep(UInt64(ms) * 1_000_000)
