export declare class NativeBrotli implements ImplicitlyCopyable {
    private constructor();
}

export declare function nativeBrotli(): NativeBrotli;
export declare function decodeBrotli(decoder: NativeBrotli, data: uint8[], finish: boolean): uint8[][];
