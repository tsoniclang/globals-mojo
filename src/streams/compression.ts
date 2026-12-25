import { NativeBrotli, nativeBrotli, decodeBrotli } from "./brotli";
import { TransformStreamTransformer } from "./model";
import { ReadableStream } from "./readable";
import { TransformStream, TransformStreamDefaultController } from "./transform";
import { WritableStream } from "./writable";

declare class NativeCodec implements ImplicitlyCopyable {
    private constructor();
}

declare function nativeCodec(window: int32, decompress: boolean, bounded: boolean): NativeCodec;
declare function nativeProcess(codec: NativeCodec, data: uint8[], finish: boolean): uint8[][];

function window(format: string): int32 {
    if (format === "gzip") return 31;
    if (format === "deflate") return 15;
    if (format === "deflate-raw") return -15;
    throw new Error("ERR_INVALID_ARG_VALUE: Unsupported compression format: " + format);
}

function deliver(controller: TransformStreamDefaultController, output: owned<uint8[][]>): void {
    let chunks = move(output);
    for (let i: uint32 = 0; i < chunks.count; i += 1) controller.enqueue(replace(chunks[i], []));
}

function stream(format: string, decompress: boolean): TransformStream {
    let callbacks = new TransformStreamTransformer();
    const codec = nativeCodec(window(format), decompress, false);
    callbacks.transform = move(async (bytes: owned<uint8[]>, controller: TransformStreamDefaultController): Task<void> => {
        deliver(controller, nativeProcess(codec, bytes, false));
    });
    callbacks.flush = move(async (controller: TransformStreamDefaultController): Task<void> => {
        deliver(controller, nativeProcess(codec, [], true));
    });
    return new TransformStream(move(callbacks));
}

export class CompressionStream implements Copyable {
    private readonly handle: TransformStream;
    constructor(format: string) { this.handle = stream(format, false); }
    readable(): ReadableStream { return this.handle.readable(); }
    writable(): WritableStream { return this.handle.writable(); }
}

export class DecompressionStream implements Copyable {
    private readonly handle: TransformStream;
    constructor(format: string) { this.handle = stream(format, true); }
    readable(): ReadableStream { return this.handle.readable(); }
    writable(): WritableStream { return this.handle.writable(); }
}

export class ContentDecoder {
    private readonly codec: NativeCodec | NativeBrotli;

    constructor(format: string) {
        this.codec = format === "br" ? nativeBrotli() : nativeCodec(window(format), true, true);
    }

    process(bytes: uint8[], finish: boolean): uint8[][] {
        if (is<NativeBrotli>(this.codec)) return decodeBrotli(this.codec, bytes, finish);
        return nativeProcess(this.codec, bytes, finish);
    }
}
