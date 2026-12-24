// Owns the Math class and its native declarations.
declare function nativeAbs(x: float64): float64;
declare function nativeCeil(x: float64): float64;
declare function nativeFloor(x: float64): float64;
declare function nativeTrunc(x: float64): float64;
declare function nativeRound(x: float64): float64;
declare function nativeSign(x: float64): float64;
declare function nativeSqrt(x: float64): float64;
declare function nativeCbrt(x: float64): float64;
declare function nativeHypot(x: float64, y: float64): float64;
declare function nativeMin(x: float64, y: float64): float64;
declare function nativeMax(x: float64, y: float64): float64;
declare function nativePow(x: float64, y: float64): float64;
declare function nativeExp(x: float64): float64;
declare function nativeLog(x: float64): float64;
declare function nativeLog2(x: float64): float64;
declare function nativeLog10(x: float64): float64;
declare function nativeSin(x: float64): float64;
declare function nativeCos(x: float64): float64;
declare function nativeTan(x: float64): float64;
declare function nativeAsin(x: float64): float64;
declare function nativeAcos(x: float64): float64;
declare function nativeAtan(x: float64): float64;
declare function nativeAtan2(y: float64, x: float64): float64;
declare function nativeSinh(x: float64): float64;
declare function nativeCosh(x: float64): float64;
declare function nativeTanh(x: float64): float64;

export class Math {
    private constructor() {}

    static abs(x: float64): float64 { return nativeAbs(x); }
    static ceil(x: float64): float64 { return nativeCeil(x); }
    static floor(x: float64): float64 { return nativeFloor(x); }
    static trunc(x: float64): float64 { return nativeTrunc(x); }
    static round(x: float64): float64 { return nativeRound(x); }
    static sign(x: float64): float64 { return nativeSign(x); }
    static sqrt(x: float64): float64 { return nativeSqrt(x); }
    static cbrt(x: float64): float64 { return nativeCbrt(x); }
    static hypot(x: float64, y: float64): float64 { return nativeHypot(x, y); }
    static min(x: float64, y: float64): float64 { return nativeMin(x, y); }
    static max(x: float64, y: float64): float64 { return nativeMax(x, y); }
    static pow(x: float64, y: float64): float64 { return nativePow(x, y); }
    static exp(x: float64): float64 { return nativeExp(x); }
    static log(x: float64): float64 { return nativeLog(x); }
    static log2(x: float64): float64 { return nativeLog2(x); }
    static log10(x: float64): float64 { return nativeLog10(x); }
    static sin(x: float64): float64 { return nativeSin(x); }
    static cos(x: float64): float64 { return nativeCos(x); }
    static tan(x: float64): float64 { return nativeTan(x); }
    static asin(x: float64): float64 { return nativeAsin(x); }
    static acos(x: float64): float64 { return nativeAcos(x); }
    static atan(x: float64): float64 { return nativeAtan(x); }
    static atan2(y: float64, x: float64): float64 { return nativeAtan2(y, x); }
    static sinh(x: float64): float64 { return nativeSinh(x); }
    static cosh(x: float64): float64 { return nativeCosh(x); }
    static tanh(x: float64): float64 { return nativeTanh(x); }
}
