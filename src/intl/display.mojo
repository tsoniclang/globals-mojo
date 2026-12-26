from std.memory import ArcPointer
from .icu import NativeIntl, International, checked, invalid, size_for, terminated, utf8
from .tags import canonical, to_id


@fieldwise_init
struct _Names(Movable):
    var service: NativeIntl
    var locale: String
    var width: Int32
    var address: Int

    def __deinit__(deinit self):
        from std.os import abort
        try:
            self._close()
        except:
            abort()

    def _close(self) raises:
        ref uc = self.service.get().uc
        var close = uc.library[].get_function[NoneType]("uldn_close" + uc.suffix)
        close(self.address)


@fieldwise_init
struct NativeNames(ImplicitlyCopyable, Identifiable):
    var names: ArcPointer[_Names]

    def __is__(self, other: Self) -> Bool:
        return self.names is other.names


def nativeNames(service: NativeIntl, locale: String, style: String, languageDisplay: String) raises -> NativeNames:
    ref uc = service.get().uc
    var create = uc.library[].get_function[Int]("uldn_openForContext" + uc.suffix)
    _ = uc.library[].get_function[NoneType]("uldn_close" + uc.suffix)
    var tag = terminated(locale)
    var options = Array[Int32, 3](fill=0)
    options[0] = Int32(1 if languageDisplay == "dialect" else 0)
    options[1] = Int32(0x200 if style == "long" else 0x201)
    options[2] = 0x301  # UDISPCTX_NO_SUBSTITUTE, so the caller can request null.
    var status = Int32(0)
    # The native calls borrow addresses from live storage (tag, options).
    var names = create(tag.as_bytes().unsafe_ptr(), options.unsafe_ptr(), Int32(3), Pointer(to=status))
    checked(status, "Display name settings")
    if not names:
        raise invalid("Display name allocation")
    var width = Int32(0 if style == "long" else 1 if style == "short" else 2)
    return NativeNames(ArcPointer(_Names(service, tag^, width, names)))


def _date_field(code: String) raises -> Int32:
    var names: List[String] = [
        "era", "year", "quarter", "month", "weekOfYear", "", "weekday", "", "",
        "day", "dayPeriod", "hour", "minute", "second", "", "timeZoneName",
    ]
    for i in range(len(names)):
        if code and code == names[i]:
            return Int32(i)
    raise invalid("Invalid date field")


def _field(names: _Names, code: String) raises -> String:
    var key = _date_field(code)
    ref service = names.service.get()
    var open = service.data.get_function[Int]("udatpg_open" + service.uc.suffix)
    var close = service.data.get_function[NoneType]("udatpg_close" + service.uc.suffix)
    var read = service.data.get_function[Int32]("udatpg_getFieldDisplayName" + service.uc.suffix)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (names.locale, label).
    var patterns = open(names.locale.as_bytes().unsafe_ptr(), Pointer(to=status))
    checked(status, "Date labels")
    if not patterns:
        raise invalid("Date label allocation")
    try:
        var size = read(patterns, key, names.width, Int(0), Int32(0), Pointer(to=status))
        var label = List[UInt16](length=size_for(status, size, "Date field"), fill=0)
        status = 0
        size = read(patterns, key, names.width, label.unsafe_ptr(), Int32(len(label)), Pointer(to=status))
        checked(status, "Date field")
        return utf8(service.uc, Span(label)[:Int(size)])
    finally:
        close(patterns)


def _identifier(service: International, kind: String, code: String) raises -> String:
    if kind == "language":
        return to_id(service.uc, canonical(service.uc, code))
    if kind == "calendar":
        for part in code.split("-"):
            if part.byte_length() < 3 or part.byte_length() > 8:
                raise invalid("Invalid calendar")
        if code == "gregory":
            return "gregorian"
        if code == "ethioaa":
            return "ethiopic-amete-alem"
        return code.copy()
    var count = code.byte_length()
    var digits = kind == "region" and count == 3
    if not digits and count != (2 if kind == "region" else 3 if kind == "currency" else 4):
        raise invalid("Invalid " + kind + " code")
    var result = code.copy()
    for i in range(count):
        var c = result.as_bytes()[i]
        if digits:
            if c < 48 or c > 57:
                raise invalid("Invalid region")
        elif 65 <= c <= 90 or 97 <= c <= 122:
            # ASCII case conversion preserves byte length and UTF-8 boundaries.
            result.unsafe_ptr_mut()[unsafe_offset=i] = c | 32 if kind == "script" and i > 0 else c & 223
        else:
            raise invalid("Invalid " + kind + " code")
    return result^


def _read(names: _Names, kind: String, id: String, mut output: List[UInt16], mut status: Int32) raises -> Int32:
    ref uc = names.service.get().uc
    if kind == "calendar" or kind == "currency":
        var value = uc.library[].get_function[Int32]("uldn_keyValueDisplayName" + uc.suffix)
        var key = terminated(kind)
        # The native calls borrow addresses from live storage (key, id, output).
        return value(names.address, key.as_bytes().unsafe_ptr(), id.as_bytes().unsafe_ptr(),
                     output.unsafe_ptr(), Int32(len(output)), Pointer(to=status))
    var label = String("locale") if kind == "language" else kind.copy()
    var read = uc.library[].get_function[Int32]("uldn_" + label + "DisplayName" + uc.suffix)
    return read(names.address, id.as_bytes().unsafe_ptr(), output.unsafe_ptr(), Int32(len(output)), Pointer(to=status))


def nativeDisplay(handle: NativeNames, kind: String, fallback: String, code: String) raises -> Optional[String]:
    ref names = handle.names[]
    if kind == "dateTimeField":
        return _field(names, code)
    var key = _identifier(names.service.get(), kind, code)
    var id = terminated(key)
    var status = Int32(0)
    var output = List[UInt16]()
    var size = _read(names, kind, id, output, status)
    # With NO_SUBSTITUTE, a valid code without a local label gives U_ILLEGAL_ARGUMENT_ERROR.
    if status == 1 or status == 2 or size < 0:
        if fallback == "none":
            return None
        if kind == "language" or kind == "calendar":
            return code.copy()
        return key^
    output.resize(size_for(status, size, "Display name"), 0)
    status = 0
    size = _read(names, kind, id, output, status)
    checked(status, "Display name")
    return utf8(names.service.get().uc, Span(output)[:Int(size)])
