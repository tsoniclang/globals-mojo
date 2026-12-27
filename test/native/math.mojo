from src.math import *
from std.math import pow, exp
from std.memory import bitcast


def check(name: String, got: Float64, want: Float64):
    if got != got and want != want:
        return
    if bitcast[DType.uint64](got) != bitcast[DType.uint64](want):
        print("wrong", name, got, want)


def pair(x: Float64, y: Float64) -> Array[Float64, 2]:
    return [x, y]


def extremes(x: Float64, y: Float64):
    check("min", nativeMin(Span(pair(x, y))), min(x, y))
    check("max", nativeMax(Span(pair(x, y))), max(x, y))


def limits():
    var nan = nativeSqrt(-1.0)
    var inf = Float64.max * 2.0
    extremes(1.0, nan)
    extremes(nan, 1.0)
    extremes(-0.0, 0.0)
    extremes(0.0, -0.0)
    extremes(-inf, 5.0)
    extremes(inf, 5.0)
    extremes(1e308, -1e308)
    extremes(1e308, 1e307)
    check("pow base one", nativePow(1.0, nan), pow(Float64(1), nan))
    check("pow infinite", nativePow(-1.0, inf), pow(Float64(-1), inf))
    if nan == nan:
        print("sqrt(-1) is a number")


def rounding():
    check("round", nativeRound(-0.5), -0.0)
    check("round", nativeRound(0.5), 1.0)
    check("round", nativeRound(1.5), 2.0)
    check("round", nativeRound(-1.5), -1.0)
    check("round", nativeRound(2.5), 3.0)
    check("round", nativeRound(-2.5), -2.0)
    check("round control", round(Float64(2.5)), 2.0)
    check("sign", nativeSign(-0.0), -0.0)
    check("sign", nativeSign(0.0), 0.0)
    check("sign", nativeSign(0.25), 1.0)
    check("sign", nativeSign(-0.25), -1.0)
    check("trunc", nativeTrunc(-0.0), -0.0)
    check("trunc", nativeTrunc(0.25), 0.0)
    check("trunc", nativeTrunc(-0.25), -0.0)
    check("floor", nativeFloor(-1.2), -2.0)
    check("ceil", nativeCeil(-1.2), -1.0)
    check("floor", nativeFloor(-2.7), -3.0)
    check("ceil", nativeCeil(-2.7), -2.0)


def main():
    limits()
    rounding()
    check("abs", nativeAbs(-2.5), 2.5)
    check("cbrt", nativeCbrt(8.0), 2.0)
    check("hypot", nativeHypot(Span(pair(3.0, 4.0))), 5.0)
    check("pow", nativePow(2.0, 10.0), 1024.0)
    check("exp", nativeExp(0.0), 1.0)
    check("exp large", nativeExp(709.7), exp(Float64(709.7)))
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
    check("round large", nativeRound(4503599627370497.0), 4503599627370497.0)
    var nan = nativeSqrt(-1.0)
    var inf = Float64.max * 2.0
    check("round nan", nativeRound(nan), nan)
    check("round inf", nativeRound(inf), inf)
    check("round -inf", nativeRound(-inf), -inf)
