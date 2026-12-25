from std.sys import argv
from tsonic_runtime.loop import Loop
from tsonic_runtime.task import Pending


def argument(index: UInt32) -> String:
    var args = argv()
    return String(args[Int(index)]) if Int(index) < len(args) else String()


def fixture(name: String) raises -> String:
    with open(name, "r") as file:
        return file.read()


def sleep(mut loop: Loop, ms: UInt32) -> Pending[NoneType]:
    return loop.sleep(UInt64(ms) * 1_000_000)
