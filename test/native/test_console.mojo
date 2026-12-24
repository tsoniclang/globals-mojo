# The output of contract/cases/console/lines.ts.

from console import nativeError, nativeLog


def main():
    nativeLog("text: hello world")
    nativeLog("empty:")
    nativeLog("")
    nativeLog("line feed: first\nsecond")
    nativeLog("unicode: café 😃 日本語")
    nativeError("error: hidden")
    nativeLog("order: one")
    nativeLog("order: two")
    nativeLog("order: three")
