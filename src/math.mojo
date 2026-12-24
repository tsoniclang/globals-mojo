# The functions of Math. The design is docs/lld/math.md, which says why the C library is used for most of them.

from std.ffi import external_call
from std.math import ceil, floor, sqrt, trunc


def nativeAbs(x: Float64) -> Float64:
    return abs(x)


def nativeCeil(x: Float64) -> Float64:
    return ceil(x)


def nativeFloor(x: Float64) -> Float64:
    return floor(x)


def nativeTrunc(x: Float64) -> Float64:
    return trunc(x)


def nativeRound(x: Float64) -> Float64:
    var down = floor(x)
    var result = down + 1.0 if x - down >= 0.5 else down
    if result == 0.0 and x < 0.0:
        return -0.0
    return result


def nativeSign(x: Float64) -> Float64:
    if x > 0.0:
        return 1.0
    if x < 0.0:
        return -1.0
    return x


def nativeSqrt(x: Float64) -> Float64:
    return sqrt(x)


def nativeCbrt(x: Float64) -> Float64:
    return external_call["cbrt", Float64](x)


def nativeHypot(x: Float64, y: Float64) -> Float64:
    return external_call["hypot", Float64](x, y)


def nativeMin(x: Float64, y: Float64) -> Float64:
    if x != x:
        return x
    if y != y:
        return y
    if x == y:
        return x if 1.0 / x < 0.0 else y
    return x if x < y else y


def nativeMax(x: Float64, y: Float64) -> Float64:
    if x != x:
        return x
    if y != y:
        return y
    if x == y:
        return x if 1.0 / x > 0.0 else y
    return x if x > y else y


def nativePow(x: Float64, y: Float64) -> Float64:
    return external_call["pow", Float64](x, y)


def nativeExp(x: Float64) -> Float64:
    return external_call["exp", Float64](x)


def nativeLog(x: Float64) -> Float64:
    return external_call["log", Float64](x)


def nativeLog2(x: Float64) -> Float64:
    return external_call["log2", Float64](x)


def nativeLog10(x: Float64) -> Float64:
    return external_call["log10", Float64](x)


def nativeSin(x: Float64) -> Float64:
    return external_call["sin", Float64](x)


def nativeCos(x: Float64) -> Float64:
    return external_call["cos", Float64](x)


def nativeTan(x: Float64) -> Float64:
    return external_call["tan", Float64](x)


def nativeAsin(x: Float64) -> Float64:
    return external_call["asin", Float64](x)


def nativeAcos(x: Float64) -> Float64:
    return external_call["acos", Float64](x)


def nativeAtan(x: Float64) -> Float64:
    return external_call["atan", Float64](x)


def nativeAtan2(y: Float64, x: Float64) -> Float64:
    return external_call["atan2", Float64](y, x)


def nativeSinh(x: Float64) -> Float64:
    return external_call["sinh", Float64](x)


def nativeCosh(x: Float64) -> Float64:
    return external_call["cosh", Float64](x)


def nativeTanh(x: Float64) -> Float64:
    return external_call["tanh", Float64](x)
