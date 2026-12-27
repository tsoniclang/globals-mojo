from std.math import isfinite, isnan


def nativeParseInteger(text: String) -> Optional[Int64]:
    try:
        return Int64(atol(text))
    except:
        return None


def nativeParseRadix(text: String, radix: Int32) -> Optional[Int64]:
    try:
        return Int64(atol(text, Int(radix)))
    except:
        return None


def nativeParseFloat(text: String) -> Optional[Float64]:
    try:
        return atof(text)
    except:
        return None


def nativeIsFinite(value: Float64) -> Bool:
    return isfinite(value)


def nativeIsNaN(value: Float64) -> Bool:
    return isnan(value)
