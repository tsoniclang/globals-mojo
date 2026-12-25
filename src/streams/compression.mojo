# Linux x86-64 z_stream. zlib verifies the structure size at initialization.
from std.ffi import OwnedDLHandle, RTLD
from std.memory import ArcPointer
from std.os import abort
from std.sys import size_of
from .input import CodecInput


@fieldwise_init
struct _Stream(TrivialRegisterPassable):
    var next_in: Int
    var avail_in: UInt32
    var total_in: UInt64
    var next_out: Int
    var avail_out: UInt32
    var total_out: UInt64
    var message: Int
    var state: Int
    var zalloc: Int
    var zfree: Int
    var opaque: Int
    var data_type: Int32
    var adler: UInt64
    var reserved: UInt64


comptime _SIZE = 65536
comptime _END = Int32(1)
comptime _BUFFER = Int32(-5)
comptime _FINISH = Int32(4)


struct _Codec(Movable):
    var library: OwnedDLHandle
    var stream: ArcPointer[_Stream]
    var decompress: Bool
    var input: CodecInput
    var members: Bool
    var boundary: Bool
    var padding: Bool

    def __init__(out self, window: Int32, decompress: Bool, members: Bool) raises:
        if members and (window != 31 or not decompress):
            raise Error("Multiple members require a gzip decoder")
        var library = OwnedDLHandle("libz.so.1", RTLD.NOW)
        var version = library.get_function[Int]("zlibVersion")
        var name = String("inflate" if decompress else "deflate")
        _ = library.get_function[Int32](name)
        _ = library.get_function[Int32](name + "End")
        var start = library.get_function[Int32](name + "Init2_")
        # The native state keeps a back pointer to the stream.
        var stream = ArcPointer(_Stream(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        var size = Int32(size_of[_Stream]())
        var status: Int32
        if decompress:
            status = start(Pointer(to=stream[]), window, version(), size)
        else:
            status = start(Pointer(to=stream[]), Int32(-1), Int32(8), window,
                           Int32(8), Int32(0), version(), size)
        if status != 0:
            raise Error(String("zlib initialization failed: ", status))
        self.stream = stream^
        self.library = library^
        self.decompress = decompress
        self.input = CodecInput()
        self.members = members
        self.boundary = False
        self.padding = False

    def __deinit__(deinit self):
        try:
            self._close()
        except:
            abort()

    def _close(self) raises:
        # Keep the library and its state borrowed through the final call.
        var name = String("inflateEnd" if self.decompress else "deflateEnd")
        var end = self.library.get_function[Int32](name)
        # An unfinished deflate reports discarded data even on ordinary cancellation.
        _ = end(Pointer(to=self.stream[]))

    def next(mut self) raises -> Optional[List[UInt8]]:
        if not self.input.ready():
            return None
        try:
            return self._pull()
        except problem:
            self.input.fail(String(problem))
            raise problem^

    def _another(mut self) raises -> Bool:
        if self.input.data[self.input.offset] == 0:
            self.padding = True
            self.input.consumed(True)
            return False
        var reset = self.library.get_function[Int32]("inflateReset")
        if reset(Pointer(to=self.stream[])) != 0:
            raise Error("Cannot reset gzip inflater")
        self.boundary = False
        return True

    def _pull(mut self) raises -> Optional[List[UInt8]]:
        var name = String("inflate" if self.decompress else "deflate")
        var call = self.library.get_function[Int32](name)
        if self.boundary and not self.input.data:
            self.input.consumed(True)
            return None
        var mode = _FINISH if self.input.final else Int32(0)
        var block = List[UInt8](unsafe_uninit_length=_SIZE)
        while True:
            if self.boundary and not self._another():
                return None
            ref stream = self.stream[]
            ref input = self.input
            var before = len(input.data) - input.offset
            stream.next_in = Int(input.data.unsafe_ptr().unsafe_offset(input.offset)) if before else 0
            stream.avail_in = UInt32(before)
            stream.next_out = Int(block.unsafe_ptr())
            stream.avail_out = UInt32(_SIZE)
            var status = call(Pointer(to=stream), mode)
            stream.next_in = 0
            stream.next_out = 0
            var count = _SIZE - Int(stream.avail_out)
            var consumed = before - Int(stream.avail_in)
            input.offset += consumed
            if status == _END:
                if stream.avail_in and not self.members:
                    raise Error("Unexpected bytes after compressed data")
                self.boundary = self.members
                if not stream.avail_in:
                    input.consumed(not self.members or input.final)
            elif status != 0 and status != _BUFFER:
                raise Error(String("Invalid compressed data: ", status))
            elif stream.avail_in == 0 and not input.final and count < _SIZE:
                input.consumed(False)
            elif not consumed and not count:
                raise Error("Incomplete compressed data")
            if count:
                block.shrink(count)
                return block^
            if not input.pending:
                return None


@fieldwise_init
struct NativeCodec(ImplicitlyCopyable, Identifiable):
    var state: ArcPointer[_Codec]

    def __is__(self, other: Self) -> Bool:
        return self.state is other.state


def nativeCodec(window: Int32, decompress: Bool, members: Bool = False) raises -> NativeCodec:
    return NativeCodec(ArcPointer(_Codec(window, decompress, members)))


def nativePut(codec: NativeCodec, var data: List[UInt8], finish: Bool) raises:
    if not codec.state[].padding:
        codec.state[].input.put(data^, finish)


def nativeNext(codec: NativeCodec) raises -> Optional[List[UInt8]]:
    return codec.state[].next()
