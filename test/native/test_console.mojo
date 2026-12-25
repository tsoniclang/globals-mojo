# The output of contract/cases/console/lines.ts.

from src.console import ConsoleState, nativeError, nativeLog


def main() raises:
    var state = ConsoleState()
    nativeLog(state, "text: hello world")
    nativeLog(state, "empty:")
    nativeLog(state, "")
    nativeLog(state, "line feed: first\nsecond")
    nativeLog(state, "unicode: café 😃 日本語")
    nativeError(state, "error: hidden")
    nativeLog(state, "order: one")
    nativeLog(state, "order: two")
    nativeLog(state, "order: three")
