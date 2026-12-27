from std.ffi import external_call
from std.bit import count_leading_zeros
from std.math import (
    acos, acosh, asin, asinh, atan, atan2, atanh, cbrt, ceil, cos, cosh,
    exp, expm1, floor, hypot, log, log1p, log2, log10, pow, sin, sinh,
    sqrt, tan, tanh, trunc,
)
from std.memory import bitcast


def nativeAbs(x: Float64) -> Float64:
    return abs(x)


def nativeCeil(x: Float64) -> Float64:
    return ceil(x)


def nativeFloor(x: Float64) -> Float64:
    return floor(x)


def nativeTrunc(x: Float64) -> Float64:
    return trunc(x)


def nativeRound(x: Float64) -> Float64:
    var lower = floor(x)
    return ceil(x) if x - lower >= 0.5 else lower


def nativeSign(x: Float64) -> Float64:
    if x > 0.0:
        return 1.0
    if x < 0.0:
        return -1.0
    return x


def nativeSqrt(x: Float64) -> Float64:
    return sqrt(x)


def nativeCbrt(x: Float64) -> Float64:
    return cbrt(x)


def nativeHypot(values: Span[Float64, _]) -> Float64:
    var result = Float64(0)
    for value in values:
        result = hypot(result, value)
    return result


def nativeMin(values: Span[Float64, _]) -> Float64:
    if len(values) == 0:
        return Float64.max * 2.0
    var result = values[0]
    for i in range(1, len(values)):
        result = min(result, values[i])
    return result


def nativeMax(values: Span[Float64, _]) -> Float64:
    if len(values) == 0:
        return -Float64.max * 2.0
    var result = values[0]
    for i in range(1, len(values)):
        result = max(result, values[i])
    return result


def nativePow(x: Float64, y: Float64) -> Float64:
    return pow(x, y)


def nativeExp(x: Float64) -> Float64:
    return exp(x)


def nativeLog(x: Float64) -> Float64:
    return log(x)


def nativeLog2(x: Float64) -> Float64:
    return log2(x)


def nativeLog10(x: Float64) -> Float64:
    return log10(x)


def nativeSin(x: Float64) -> Float64:
    return sin(x)


def nativeCos(x: Float64) -> Float64:
    return cos(x)


def nativeTan(x: Float64) -> Float64:
    return tan(x)


def nativeAsin(x: Float64) -> Float64:
    return asin(x)


def nativeAcos(x: Float64) -> Float64:
    return acos(x)


def nativeAtan(x: Float64) -> Float64:
    return atan(x)


def nativeAtan2(y: Float64, x: Float64) -> Float64:
    return atan2(y, x)


def nativeSinh(x: Float64) -> Float64:
    return sinh(x)


def nativeCosh(x: Float64) -> Float64:
    return cosh(x)


def nativeTanh(x: Float64) -> Float64:
    return tanh(x)


def nativeAcosh(x: Float64) -> Float64:
    return acosh(x)


def nativeAsinh(x: Float64) -> Float64:
    return asinh(x)


def nativeAtanh(x: Float64) -> Float64:
    return atanh(x)


def nativeClz32(x: Int32) -> Int32:
    return Int32(count_leading_zeros(bitcast[DType.uint32](x)))


def nativeExpm1(x: Float64) -> Float64:
    return expm1(x)


def nativeFround(x: Float64) -> Float64:
    return Float64(Float32(x))


def nativeImul(x: Int32, y: Int32) -> Int32:
    return x * y


def nativeLog1p(x: Float64) -> Float64:
    return log1p(x)


def nativeRandom() -> Float64:
    var bits: UInt64 = 0
    external_call["arc4random_buf", NoneType](Pointer(to=bits), UInt64(8))
    return Float64(bits >> 11) * (1.0 / 9007199254740992.0)
