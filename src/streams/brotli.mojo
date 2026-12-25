# A streaming decoder owns the library until its native state is released.
from std.ffi import OwnedDLHandle, RTLD
from std.memory import ArcPointer
from std.os import abort


struct BrotliDecoder(Movable):
    var library: OwnedDLHandle
    var state: Int
    var chunk: Int
    var remaining: Int64
    var done: Bool

    def __init__(out self, chunkSize: UInt32, maxOutputLength: Int64) raises:
        if chunkSize == 0 or maxOutputLength < 0:
            raise Error("ERR_OUT_OF_RANGE: Invalid Brotli output limit")
        var owner: OwnedDLHandle
        try:
            owner = OwnedDLHandle("libbrotlidec.so.1", RTLD.NOW)
        except:
            raise Error("Brotli decompression requires libbrotlidec.so.1")
        _ = owner.get_function[NoneType]("BrotliDecoderDestroyInstance")
        _ = owner.get_function[Int32]("BrotliDecoderDecompressStream")
        var create = owner.get_function[Int]("BrotliDecoderCreateInstance")
        var state = create(Int(0), Int(0), Int(0))
        if not state:
            raise Error("Cannot allocate Brotli decoder")
        self.library = owner^
        self.state = state
        self.chunk = Int(chunkSize)
        self.remaining = maxOutputLength
        self.done = False

    def __deinit__(deinit self):
        try:
            self._close()
        except:
            abort()

    def _close(self) raises:
        var release = self.library.get_function[NoneType]("BrotliDecoderDestroyInstance")
        release(self.state)

    def process(mut self, data: Span[UInt8, _], finish: Bool) raises -> List[List[UInt8]]:
        var result = List[List[UInt8]]()
        if self.done:
            if len(data):
                raise Error("Unexpected bytes after Brotli data")
            return result^
        var decode = self.library.get_function[Int32]("BrotliDecoderDecompressStream")
        var available = len(data)
        var source = data.unsafe_ptr()
        while True:
            var capacity = min(self.chunk, Int(self.remaining) + 1)
            var buffer = List[UInt8](unsafe_uninit_length=capacity)
            var room = capacity
            var dest = buffer.unsafe_ptr()
            var status = decode(self.state, Pointer(to=available), Pointer(to=source),
                                Pointer(to=room), Pointer(to=dest), Int(0))
            if status == 0:
                raise Error("Invalid Brotli data")
            var written = capacity - room
            if Int64(written) > self.remaining:
                raise Error("ERR_OUT_OF_RANGE: The buffer is too large")
            if written:
                self.remaining -= Int64(written)
                buffer.shrink(written)
                result.append(buffer^)
            if status == 1:
                if available:
                    raise Error("Unexpected bytes after Brotli data")
                self.done = True
                break
            if status == 2:
                if finish:
                    raise Error("Incomplete Brotli data")
                break
            if status != 3 or written == 0:
                raise Error("Brotli decoder made no progress")
        return result^


@fieldwise_init
struct NativeBrotli(ImplicitlyCopyable, Identifiable):
    var decoder: ArcPointer[BrotliDecoder]

    def __is__(self, other: Self) -> Bool:
        return self.decoder is other.decoder


def nativeBrotli() raises -> NativeBrotli:
    return NativeBrotli(ArcPointer(BrotliDecoder(65536, 4294967295)))


def decodeBrotli(decoder: NativeBrotli, data: List[UInt8], finish: Bool) raises -> List[List[UInt8]]:
    return decoder.decoder[].process(Span(data), finish)
