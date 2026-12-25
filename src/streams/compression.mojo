# Linux x86-64 z_stream. zlib verifies the structure size at initialization.
from std.ffi import OwnedDLHandle, RTLD
from std.memory import ArcPointer
from std.os import abort
from std.sys import size_of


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
    var finished: Bool
    var limit: Optional[Int64]

    def __init__(out self, window: Int32, decompress: Bool, bounded: Bool) raises:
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
        self.finished = False
        self.limit = Optional[Int64](4_294_967_295) if bounded else None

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

    def process(mut self, bytes: List[UInt8], finish: Bool) raises -> List[List[UInt8]]:
        var result = List[List[UInt8]]()
        if self.finished:
            if len(bytes) > 0:
                raise Error("Unexpected bytes after compressed data")
            return result^
        var name = String("inflate" if self.decompress else "deflate")
        var call = self.library.get_function[Int32](name)
        ref stream = self.stream[]
        stream.next_in = Int(bytes.unsafe_ptr())
        stream.avail_in = UInt32(len(bytes))
        var mode = _FINISH if finish else Int32(0)
        try:
            while True:
                var out = List[UInt8](length=_SIZE, fill=0)
                stream.next_out = Int(out.unsafe_ptr())
                stream.avail_out = UInt32(_SIZE)
                var before = stream.avail_in
                var status = call(Pointer(to=stream), mode)
                var count = _SIZE - Int(stream.avail_out)
                stream.next_out = 0
                if count > 0:
                    if self.limit:
                        if Int64(count) > self.limit.value():
                            raise Error("ERR_OUT_OF_RANGE: The buffer is too large")
                        self.limit.value() -= Int64(count)
                    out.resize(count, 0)
                    result.append(out^)
                if status == _END:
                    if stream.avail_in:
                        raise Error("Unexpected bytes after compressed data")
                    self.finished = True
                    break
                if status != 0 and status != _BUFFER:
                    raise Error(String("Invalid compressed data: ", status))
                if stream.avail_in == 0 and not finish and count < _SIZE:
                    break
                if before == stream.avail_in and count == 0:
                    raise Error("Incomplete compressed data")
        finally:
            stream.next_in = 0
            stream.next_out = 0
        return result^


@fieldwise_init
struct NativeCodec(ImplicitlyCopyable, Identifiable):
    var state: ArcPointer[_Codec]

    def __is__(self, other: Self) -> Bool:
        return self.state is other.state


def nativeCodec(window: Int32, decompress: Bool, bounded: Bool) raises -> NativeCodec:
    return NativeCodec(ArcPointer(_Codec(window, decompress, bounded)))


def nativeProcess(codec: NativeCodec, data: List[UInt8], finish: Bool) raises -> List[List[UInt8]]:
    return codec.state[].process(data, finish)
