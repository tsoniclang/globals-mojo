// Owns the console class and its native declarations.
declare function nativeLog(text: string): void;
declare function nativeError(text: string): void;

export class console {
    private constructor() {}

    static log(text: string): void { nativeLog(text); }
    static error(text: string): void { nativeError(text); }
}
