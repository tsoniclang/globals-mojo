# The output of console. The design is docs/lld/console.md.

from std.sys import stderr


def nativeLog(text: String):
    print(text)


def nativeError(text: String):
    print(text, file=stderr)
