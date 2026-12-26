from std.ffi import OwnedDLHandle, RTLD
from std.memory import ArcPointer
from ..system.loader import service
from .input import CodecInput
from ..system.libraries import BROTLIDEC


def _open() raises -> OwnedDLHandle:
    var owner: OwnedDLHandle
    try:
        owner = OwnedDLHandle(BROTLIDEC, RTLD.NOW | RTLD.NODELETE)
    except:
        raise Error(String("Brotli decompression requires ", BROTLIDEC))
    return owner^


def _handle() raises -> ref[ImmUntrackedOrigin] OwnedDLHandle:
    return service["brotli_decoder_handle"](_open)[]


comptime _Call[R: TrivialRegisterPassable] = type_of(_handle().get_function[R](""))


struct _Calls(Movable):
    var BrotliDecoderCreateInstance: _Call[Int]
    var BrotliDecoderDestroyInstance: _Call[NoneType]
    var BrotliDecoderDecompressStream: _Call[Int32]

    def __init__(out self) raises:
        ref lib = _handle()
        self.BrotliDecoderCreateInstance = lib.get_function[Int]("BrotliDecoderCreateInstance")
        self.BrotliDecoderDestroyInstance = lib.get_function[NoneType]("BrotliDecoderDestroyInstance")
        self.BrotliDecoderDecompressStream = lib.get_function[Int32]("BrotliDecoderDecompressStream")


def _load() raises -> _Calls:
    return _Calls()


struct BrotliCodec(Movable):
    var calls: Pointer[_Calls, ImmUntrackedOrigin]
    var state: Int
    var chunk: Int
    var input: CodecInput

    def __init__(out self, chunkSize: UInt32) raises:
        if chunkSize == 0:
            raise Error("ERR_OUT_OF_RANGE: Invalid Brotli chunk size")
        var calls = service["brotli_decoder"](_load)
        var create = calls[].BrotliDecoderCreateInstance
        var state = create(Int(0), Int(0), Int(0))
        if not state:
            raise Error("Cannot allocate Brotli decoder")
        self.calls = calls
        self.state = state
        self.chunk = Int(chunkSize)
        self.input = CodecInput()

    def __deinit__(deinit self):
        var release = self.calls[].BrotliDecoderDestroyInstance
        release(self.state)

    def pull(mut self, data: Span[UInt8, _]) raises -> Optional[List[UInt8]]:
        if not self.input.ready():
            return None
        var decode = self.calls[].BrotliDecoderDecompressStream
        ref input = self.input
        var available = len(data) - input.offset
        # The codec writes into reserved storage and only the filled bytes are read.
        var source = data.unsafe_ptr().unsafe_offset(input.offset)
        var buffer = List[UInt8](unsafe_uninit_length=self.chunk)
        var room = self.chunk
        var dest = buffer.unsafe_ptr()
        var status = decode(self.state, Pointer(to=available), Pointer(to=source),
                            Pointer(to=room), Pointer(to=dest), Int(0))
        var written = self.chunk - room
        input.offset = len(data) - available
        if status == 0:
            raise Error("Invalid Brotli data")
        if status == 1:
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


struct BrotliDecoder(Movable):
    var codec: BrotliCodec
    var data: List[UInt8]

    def __init__(out self, chunkSize: UInt32) raises:
        self.codec = BrotliCodec(chunkSize)
        self.data = []

    def put(mut self, var data: List[UInt8], finish: Bool) raises:
        self.codec.input.begin(len(data), finish)
        self.data = data^

    def next(mut self) raises -> Optional[List[UInt8]]:
        try:
            var value = self.codec.pull(Span(self.data))
            if self.codec.input.ended and self.codec.input.offset < len(self.data):
                raise Error("Unexpected bytes after Brotli data")
            if not self.codec.input.pending:
                self.data = []
            return value^
        except problem:
            self.codec.input.fail(String(problem))
            self.data = []
            raise problem^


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
