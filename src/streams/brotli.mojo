# A streaming decoder owns the library until its native state is released.
from std.ffi import OwnedDLHandle, RTLD
from std.memory import ArcPointer
from std.os import abort
from .input import CodecInput


struct BrotliDecoder(Movable):
    var library: OwnedDLHandle
    var state: Int
    var chunk: Int
    var input: CodecInput

    def __init__(out self, chunkSize: UInt32) raises:
        if chunkSize == 0:
            raise Error("ERR_OUT_OF_RANGE: Invalid Brotli chunk size")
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
        self.input = CodecInput()

    def __deinit__(deinit self):
        try:
            self._close()
        except:
            abort()

    def _close(self) raises:
        var release = self.library.get_function[NoneType]("BrotliDecoderDestroyInstance")
        release(self.state)

    def put(mut self, var data: List[UInt8], finish: Bool) raises:
        self.input.put(data^, finish)

    def next(mut self) raises -> Optional[List[UInt8]]:
        if not self.input.ready():
            return None
        try:
            return self._pull()
        except problem:
            self.input.fail(String(problem))
            raise problem^

    def _pull(mut self) raises -> Optional[List[UInt8]]:
        var decode = self.library.get_function[Int32]("BrotliDecoderDecompressStream")
        ref input = self.input
        var available = len(input.data) - input.offset
        var source = input.data.unsafe_ptr().unsafe_offset(input.offset)
        var buffer = List[UInt8](unsafe_uninit_length=self.chunk)
        var room = self.chunk
        var dest = buffer.unsafe_ptr()
        var status = decode(self.state, Pointer(to=available), Pointer(to=source),
                            Pointer(to=room), Pointer(to=dest), Int(0))
        var written = self.chunk - room
        input.offset = len(input.data) - available
        if status == 0:
            raise Error("Invalid Brotli data")
        if status == 1:
            if available:
                raise Error("Unexpected bytes after Brotli data")
            input.consumed(True)
        elif status == 2:
            if input.final:
                raise Error("Incomplete Brotli data")
            input.consumed(False)
        elif status != 3 or written == 0:
            raise Error("Brotli decoder made no progress")
        if not written:
            return None
        buffer.shrink(written)
        return buffer^


@fieldwise_init
struct NativeBrotli(ImplicitlyCopyable, Identifiable):
    var decoder: ArcPointer[BrotliDecoder]

    def __is__(self, other: Self) -> Bool:
        return self.decoder is other.decoder


def nativeBrotli() raises -> NativeBrotli:
    return NativeBrotli(ArcPointer(BrotliDecoder(65536)))


def putBrotli(decoder: NativeBrotli, var data: List[UInt8], finish: Bool) raises:
    decoder.decoder[].put(data^, finish)


def nextBrotli(decoder: NativeBrotli) raises -> Optional[List[UInt8]]:
    return decoder.decoder[].next()
