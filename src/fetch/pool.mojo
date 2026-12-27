from ..network.pool import NativePool


struct Pool(Defaultable, Movable):
    var idle: NativePool

    def __init__(out self):
        self.idle = NativePool(8, 64, 4_000_000_000, True, True)


def fetchPool(mut pool: Pool) -> NativePool:
    return pool.idle
