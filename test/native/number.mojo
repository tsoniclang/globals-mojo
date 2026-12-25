from std.memory import bitcast
from std.sys import argv
from src.number import *


def check_int(text: String):
    var parsed = nativeParseInteger(text)
    try:
        var expected = Int64(atol(text))
        if not parsed or parsed.value() != expected:
            print("integer", text)
    except:
        if parsed:
            print("expected bad integer", text)
    for base in [0, 2, 8, 10, 16, 36, 1, 37, -2]:
        var actual = nativeParseRadix(text, Int32(base))
        try:
            var value = Int64(atol(text, base))
            if not actual or actual.value() != value:
                print("radix", base, text)
        except:
            if actual:
                print("expected bad base", base, text)


def check_float(text: String):
    var parsed = nativeParseFloat(text)
    try:
        var expected = atof(text)
        if not parsed:
            print("no float", text)
        elif bitcast[DType.uint64](parsed.value()) != bitcast[DType.uint64](expected):
            print("float", text)
    except:
        if parsed:
            print("expected bad float", text)


def main():
    for i in range(1, len(argv())):
        var text = String(argv()[i])
        check_int(text)
        check_float(text)
    if nativeParseInteger("12px") or nativeParseFloat("12px"):
        print("suffix")
    if not nativeIsFinite(-0.0) or nativeIsNaN(0.0):
        print("zero")
