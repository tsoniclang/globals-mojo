from std.sys import argv


def argument(index: UInt32) -> String:
    var args = argv()
    return String(args[Int(index)]) if Int(index) < len(args) else String()


def fixture(name: String) raises -> String:
    with open(name, "r") as file:
        return file.read()
