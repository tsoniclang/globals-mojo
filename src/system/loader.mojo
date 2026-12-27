from std.atomic import Atomic
from std.ffi import OwnedDLHandle, RTLD, external_call
from std.memory.alloc import unsafe_alloc
from std.sys import inlined_assembly, is_defined
from std.sys.info import CompilationTarget
from ..system import PACKAGE


def open_library(name: String) raises -> OwnedDLHandle:
    comptime flags = RTLD.NOW | RTLD.NODELETE
    comptime if CompilationTarget.is_linux() and not is_defined["TSONIC_SANITIZER_TEST"]():
        # Prefer the library's own symbols over LLVM's embedded codecs.
        comptime deepbind = 0x8
        return OwnedDLHandle(name, flags | deepbind)
    else:
        return OwnedDLHandle(name, flags)


@always_inline
def _word[key: StaticString]() -> Pointer[Atomic[UInt64], MutUnsafeAnyOrigin]:
    comptime name = PACKAGE + key
    var address: Int
    comptime if CompilationTarget.is_linux():
        address = inlined_assembly[
            ".comm " + name + ",8,8\n\tleaq " + name + "(%rip), $0",
            Int, constraints="=r", has_side_effect=False,
        ]()
    else:
        address = inlined_assembly[
            ".comm _" + name + ",8,3\n\tadrp $0, _" + name + "@GOTPAGE\n\tldr $0, [$0, _" + name + "@GOTPAGEOFF]",
            Int, constraints="=r", has_side_effect=False,
        ]()
    # The linker supplies one aligned zero word per package and service.
    return Pointer[Atomic[UInt64], MutUnsafeAnyOrigin](unsafe_from_address=address)


@no_inline
def _publish[T: Movable](mut cell: Atomic[UInt64], make: def() thin raises -> T) raises -> UInt64:
    var old = UInt64(0)
    while True:
        if cell.compare_exchange(old, 1):
            try:
                var record = make()
                # One completed record stays live for workers and destructors until process exit.
                var storage = unsafe_alloc[T](1)
                storage.unsafe_write(record^)
                var address = UInt64(Int(storage))
                cell.store(address)
                return address
            except error:
                cell.store(0)
                raise error^
        if old > 1:
            return old
        _ = external_call["sched_yield", Int32]()
        old = 0


@always_inline
def service[key: StaticString, T: Movable](make: def() thin raises -> T) raises -> Pointer[T, ImmUntrackedOrigin]:
    var cell = _word[key]()
    var address = cell[].load()
    if address <= 1:
        address = _publish(cell[], make)
    # Only the constructor for this key publishes a T and its address never changes.
    return Pointer[T, ImmUntrackedOrigin](unsafe_from_address=Int(address))
