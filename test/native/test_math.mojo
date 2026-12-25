# The output of contract/cases/math/limits.ts and roots-and-rounding.ts, one after the other.

from src.math import *


def negativezero(x: Float64) -> Bool:
    return x == 0.0 and 1.0 / x < 0.0


def positivezero(x: Float64) -> Bool:
    return x == 0.0 and 1.0 / x > 0.0


def text(x: Float64) -> String:
    """The text of the language for a whole number. The cases have no other."""
    if negativezero(x):
        return "-0"
    return String(Int64(x))


def truth(x: Bool) -> String:
    return "true" if x else "false"


def pair(x: Float64, y: Float64) -> Array[Float64, 2]:
    return [x, y]


def limits():
    var nan = nativeSqrt(-1.0)
    var inf = Float64.max * 2.0
    var neg = -inf
    var a = nativeMin(Span(pair(1.0, nan)))
    var b = nativeMin(Span(pair(nan, 1.0)))
    var c = nativeMax(Span(pair(1.0, nan)))
    var d = nativeMax(Span(pair(nan, 1.0)))
    print("min(1, NaN) is NaN: " + truth(a != a))
    print("min(NaN, 1) is NaN: " + truth(b != b))
    print("max(1, NaN) is NaN: " + truth(c != c))
    print("max(NaN, 1) is NaN: " + truth(d != d))
    print("min(0, -0) is negative zero: " + truth(negativezero(nativeMin(Span(pair(0.0, -0.0))))))
    print("min(-0, 0) is negative zero: " + truth(negativezero(nativeMin(Span(pair(-0.0, 0.0))))))
    print("max(0, -0) is positive zero: " + truth(positivezero(nativeMax(Span(pair(0.0, -0.0))))))
    print("max(-0, 0) is positive zero: " + truth(positivezero(nativeMax(Span(pair(-0.0, 0.0))))))
    print("min(-inf, 5) is -inf: " + truth(nativeMin(Span(pair(neg, 5.0))) == neg))
    print("max(inf, 5) is inf: " + truth(nativeMax(Span(pair(inf, 5.0))) == inf))
    print("min(inf, 5) is 5: " + truth(nativeMin(Span(pair(inf, 5.0))) == 5.0))
    print("max(-inf, 5) is 5: " + truth(nativeMax(Span(pair(neg, 5.0))) == 5.0))
    print("min(1e308, -1e308) is -1e308: " + truth(nativeMin(Span(pair(1e308, -1e308))) == -1e308))
    print("max(1e308, -1e308) is 1e308: " + truth(nativeMax(Span(pair(1e308, -1e308))) == 1e308))
    print("min(1e308, 1e307) is 1e307: " + truth(nativeMin(Span(pair(1e308, 1e307))) == 1e307))


def rounding():
    var nan = nativeSqrt(-1.0)
    print("sqrt(-1) is NaN: " + truth(nan != nan))
    print("round(-0.5) is negative zero: " + truth(negativezero(nativeRound(-0.5))))
    print("round(0.5): " + text(nativeRound(0.5)))
    print("round(1.5): " + text(nativeRound(1.5)))
    print("round(-1.5): " + text(nativeRound(-1.5)))
    print("round(2.5): " + text(nativeRound(2.5)))
    print("sign(-0) is negative zero: " + truth(negativezero(nativeSign(-0.0))))
    print("sign(0): " + text(nativeSign(0.0)))
    print("sign(0.25): " + text(nativeSign(0.25)))
    print("sign(-0.25): " + text(nativeSign(-0.25)))
    print("trunc(-0) is negative zero: " + truth(negativezero(nativeTrunc(-0.0))))
    print("trunc(0.25): " + text(nativeTrunc(0.25)))
    print("trunc(-0.25) is negative zero: " + truth(negativezero(nativeTrunc(-0.25))))
    print("floor(-1.2): " + text(nativeFloor(-1.2)))
    print("ceil(-1.2): " + text(nativeCeil(-1.2)))
    print("floor(-2.7): " + text(nativeFloor(-2.7)))
    print("ceil(-2.7): " + text(nativeCeil(-2.7)))


def check(name: String, got: Float64, want: Float64):
    if not (got == want or (got != got and want != want)):
        print("wrong", name, got, want)


def main():
    limits()
    rounding()
    check("abs", nativeAbs(-2.5), 2.5)
    check("cbrt", nativeCbrt(8.0), 2.0)
    check("hypot", nativeHypot(Span(pair(3.0, 4.0))), 5.0)
    check("pow base one", nativePow(1.0, nativeSqrt(-1.0)), nativeSqrt(-1.0))
    check("pow infinite", nativePow(-1.0, Float64.max * 2.0), nativeSqrt(-1.0))
    check("pow", nativePow(2.0, 10.0), 1024.0)
    check("exp", nativeExp(0.0), 1.0)
    check("exp large", nativeExp(709.7), 1.6549840276802644e308)
    check("log", nativeLog(1.0), 0.0)
    check("log2", nativeLog2(8.0), 3.0)
    check("log10", nativeLog10(1000.0), 3.0)
    check("sin", nativeSin(0.0), 0.0)
    check("cos", nativeCos(0.0), 1.0)
    check("tan", nativeTan(0.0), 0.0)
    check("asin", nativeAsin(1.0), 1.5707963267948966)
    check("acos", nativeAcos(1.0), 0.0)
    check("atan", nativeAtan(1.0), 0.7853981633974483)
    check("atan2", nativeAtan2(1.0, 0.0), 1.5707963267948966)
    check("sinh", nativeSinh(0.0), 0.0)
    check("cosh", nativeCosh(0.0), 1.0)
    check("tanh", nativeTanh(0.0), 0.0)
    check("round half", nativeRound(0.49999999999999994), 0.0)
