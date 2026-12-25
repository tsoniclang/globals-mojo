# A view has value semantics. Its immutable backing store stays shared.
from std.memory import ArcPointer


@fieldwise_init
struct NativeBlob(ImplicitlyCopyable, Identifiable):
    var data: ArcPointer[List[UInt8]]
    var offset: Int
    var count: Int
    var media: String

    def __is__(self, other: Self) -> Bool:
        return (self.data is other.data and self.offset == other.offset
                and self.count == other.count and self.media == other.media)


def storeBytes(data: Span[UInt8, _], media: String) -> NativeBlob:
    var list = List[UInt8](capacity=len(data))
    list.extend(data)
    return NativeBlob(ArcPointer(list^), 0, len(data), media)


def byteRange(blob: NativeBlob, start: Int64, end: Int64, media: String) -> NativeBlob:
    return NativeBlob(blob.data.copy(), blob.offset + Int(start), Int(end - start), media)


def readBytes(blob: NativeBlob) -> List[UInt8]:
    var out = List[UInt8](capacity=blob.count)
    out.extend(Span(blob.data[])[blob.offset:blob.offset + blob.count])
    return out^


def byteCount(blob: NativeBlob) -> Int64:
    return Int64(blob.count)


def mediaTypeOf(blob: NativeBlob) -> String:
    return blob.media
