from tsonic_runtime.loop import Loop
from .handles import NativeTimer, Tick, schedule


def nativeSetTimeout[F: Tick, //](mut loop: Loop, var callback: F, milliseconds: UInt32) -> NativeTimer:
    return schedule(loop, callback^, milliseconds, False)


def nativeSetInterval[F: Tick, //](mut loop: Loop, var callback: F, milliseconds: UInt32) -> NativeTimer:
    return schedule(loop, callback^, milliseconds, True)


def nativeSetImmediate[F: Tick, //](mut loop: Loop, var callback: F) -> NativeTimer:
    return schedule(loop, callback^, 0, False)


def nativeQueueMicrotask[F: Tick, //](mut loop: Loop, var callback: F):
    _ = schedule(loop, callback^, 0, False)


def nativeCancel(mut loop: Loop, timer: NativeTimer):
    timer.cancel(loop)


def nativeRefresh(mut loop: Loop, timer: NativeTimer):
    timer.refresh(loop)


def nativeHasRef(timer: NativeTimer) -> Bool:
    return timer.has_ref()


def nativeRef(timer: NativeTimer):
    timer.set_ref(True)


def nativeUnref(timer: NativeTimer):
    timer.set_ref(False)


def nativeCancelled(timer: NativeTimer) -> Bool:
    return timer.cancelled()
