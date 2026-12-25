# The functions of Math. The design is docs/lld/math.md, which says why the C library is used for most of them.

from std.ffi import external_call
from std.math import ceil, floor, isinf, sqrt, trunc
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


def nativeHypot(values: Span[Float64, _]) -> Float64:
    var maximum = 0.0
    var sum = 0.0
    var has_nan = False
    var nan_value = 0.0
    for i in range(len(values)):
        var value = abs(values[i])
        if isinf(value):
            return value
        if value != value:
            if not has_nan:
                has_nan = True
                nan_value = value
            continue
        if value > maximum:
            if maximum == 0.0:
                maximum = value
                sum = 1.0
            else:
                var ratio = maximum / value
                sum = sum * ratio * ratio + 1.0
                maximum = value
        elif value != 0.0:
            var ratio = value / maximum
            sum += ratio * ratio
    if has_nan:
        return nan_value
    if maximum == 0.0:
        return 0.0
    return maximum * sqrt(sum)


def nativeMin(values: Span[Float64, _]) -> Float64:
    var result = Float64.max * 2.0
    for i in range(len(values)):
        var value = values[i]
        if value != value:
            return value
        if value < result or (value == result and value == 0.0 and 1.0 / value < 0.0):
            result = value
    return result


def nativeMax(values: Span[Float64, _]) -> Float64:
    var result = -Float64.max * 2.0
    for i in range(len(values)):
        var value = values[i]
        if value != value:
            return value
        if value > result or (value == result and value == 0.0 and 1.0 / value > 0.0):
            result = value
    return result


def nativePow(x: Float64, y: Float64) -> Float64:
    if y == 0.0:
        return 1.0
    if y != y:
        return y
    if (x == 1.0 or x == -1.0) and isinf(y):
        return sqrt(-1.0)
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


def nativeAcosh(x: Float64) -> Float64:
    return external_call["acosh", Float64](x)


def nativeAsinh(x: Float64) -> Float64:
    return external_call["asinh", Float64](x)


def nativeAtanh(x: Float64) -> Float64:
    return external_call["atanh", Float64](x)


def nativeClz32(x: Int32) -> Int32:
    var bits = bitcast[DType.uint32](x)
    if bits == 0:
        return 32
    var count: Int32 = 0
    if (bits & UInt32(0xFFFF0000)) == 0:
        count += 16
        bits <<= 16
    if (bits & UInt32(0xFF000000)) == 0:
        count += 8
        bits <<= 8
    if (bits & UInt32(0xF0000000)) == 0:
        count += 4
        bits <<= 4
    if (bits & UInt32(0xC0000000)) == 0:
        count += 2
        bits <<= 2
    if (bits & UInt32(0x80000000)) == 0:
        count += 1
    return count


def nativeExpm1(x: Float64) -> Float64:
    return external_call["expm1", Float64](x)


def nativeFround(x: Float64) -> Float64:
    return Float64(Float32(x))


def nativeImul(x: Int32, y: Int32) -> Int32:
    var left = UInt64(bitcast[DType.uint32](x))
    var right = UInt64(bitcast[DType.uint32](y))
    var product = (left * right) & UInt64(0xFFFFFFFF)
    return bitcast[DType.int32](UInt32(product))


def nativeLog1p(x: Float64) -> Float64:
    return external_call["log1p", Float64](x)


def nativeRandom() -> Float64:
    var bits: UInt64 = 0
    external_call["arc4random_buf", NoneType](Pointer(to=bits), UInt64(8))
    return Float64(bits >> 11) * (1.0 / 9007199254740992.0)
