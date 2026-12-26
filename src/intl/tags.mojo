from std.collections import Set
from .icu import NativeIntl, ICU, checked, bytes_for, size_for, invalid, terminated
from ..text.cstring import copied


def locale_text(uc: ICU, name: String, text: String) raises -> String:
    var convert = uc.library[].get_function[Int32](name + uc.suffix)
    var input = terminated(text)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (input, result).
    var length = convert(input.as_bytes().unsafe_ptr(), Int(0), Int32(0), Pointer(to=status))
    var result = String()
    result.resize(size_for(status, length, name))
    status = 0
    length = convert(input.as_bytes().unsafe_ptr(), result.unsafe_ptr_mut(), Int32(result.byte_length()), Pointer(to=status))
    checked(status, name)
    result.resize(Int(length))
    return result^


def to_tag(uc: ICU, locale: String) raises -> String:
    var convert = uc.library[].get_function[Int32]("uloc_toLanguageTag" + uc.suffix)
    var input = terminated(locale)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (input, result).
    var length = convert(input.as_bytes().unsafe_ptr(), Int(0), Int32(0), Int8(1), Pointer(to=status))
    var result = String()
    result.resize(size_for(status, length, "Invalid language tag"))
    status = 0
    length = convert(input.as_bytes().unsafe_ptr(), result.unsafe_ptr_mut(), Int32(result.byte_length()),
                     Int8(1), Pointer(to=status))
    checked(status, "Invalid language tag")
    result.resize(Int(length))
    return result^


def to_id(uc: ICU, tag: String) raises -> String:
    var read = uc.library[].get_function[Int32]("uloc_forLanguageTag" + uc.suffix)
    var input = terminated(tag)
    var count = bytes_for(tag)
    var parsed = Int32(0)
    var status = Int32(0)
    # The native calls borrow addresses from live storage (input, result).
    var length = read(input.as_bytes().unsafe_ptr(), Int(0), Int32(0), Pointer(to=parsed), Pointer(to=status))
    if count == 0 or parsed != count:
        raise invalid("Invalid language tag")
    var result = String()
    result.resize(size_for(status, length, "Invalid language tag"))
    status = 0
    length = read(input.as_bytes().unsafe_ptr(), result.unsafe_ptr_mut(), Int32(result.byte_length()),
                  Pointer(to=parsed), Pointer(to=status))
    checked(status, "Invalid language tag")
    result.resize(Int(length))
    return locale_text(uc, "uloc_canonicalize", result)


def canonical(uc: ICU, tag: String) raises -> String:
    var parts = tag.split("-")
    var length = parts[0].byte_length()
    if length < 2 or length == 4 or length > 8:
        raise invalid("Invalid language tag")
    return to_tag(uc, to_id(uc, tag))


def canonical_list(uc: ICU, tags: Span[String, _]) raises -> List[String]:
    var result = List[String]()
    var seen = Set[String]()
    for item in tags:
        var tag: String
        try:
            tag = canonical(uc, item)
        except:
            raise Error("Invalid language tag")
        if tag not in seen:
            seen.add(tag)
            result.append(tag^)
    return result^


def select(uc: ICU, tags: Span[String, _]) raises -> String:
    var requested = canonical_list(uc, tags)
    var available = uc.library[].get_function[Int]("uloc_getAvailable" + uc.suffix)
    var count = uc.library[].get_function[Int32]("uloc_countAvailable" + uc.suffix)
    var total = Int(count())
    for tag in requested:
        var locale = to_id(uc, tag)
        var language = locale_text(uc, "uloc_getLanguage", locale)
        if language:
            for i in range(total):
                var address = available(Int32(i))
                if address == 0:
                    raise invalid("Missing ICU locale")
                if copied(address) == language:
                    return to_tag(uc, locale_text(uc, "uloc_getBaseName", locale))
    var current = uc.library[].get_function[Int]("uloc_getDefault" + uc.suffix)
    var fallback = current()
    if not fallback:
        raise invalid("Missing default locale")
    return to_tag(uc, copied(fallback))


def _build(uc: ICU, builder: Int) raises -> String:
    var finish = uc.library[].get_function[Int32]("ulocbld_buildLocaleID" + uc.suffix)
    var status = Int32(0)
    var len = finish(builder, Int(0), Int32(0), Pointer(to=status))
    var output = String()
    output.resize(size_for(status, len, "Invalid locale option"))
    status = 0
    # ICU writes through the address of a sized output buffer.
    len = finish(builder, output.unsafe_ptr_mut(), Int32(output.byte_length()), Pointer(to=status))
    checked(status, "Invalid locale option")
    output.resize(Int(len))
    return output^


def _set(uc: ICU, builder: Int, key: String, value: String) raises:
    if not value or "\0" in value:
        raise invalid("Invalid locale option")
    if key == "Language" or key == "Script" or key == "Region":
        var set = uc.library[].get_function[NoneType]("ulocbld_set" + key + uc.suffix)
        # The native calls borrow addresses from live storage (value, key).
        set(builder, value.as_bytes().unsafe_ptr(), bytes_for(value))
    else:
        var put = uc.library[].get_function[NoneType]("ulocbld_setUnicodeLocaleKeyword" + uc.suffix)
        put(builder, key.as_bytes().unsafe_ptr(), bytes_for(key), value.as_bytes().unsafe_ptr(), bytes_for(value))


def nativeOverride(state: NativeIntl, locale: String, key: String, value: String) raises -> String:
    ref uc = state.get().uc
    var create = uc.library[].get_function[Int]("ulocbld_open" + uc.suffix)
    var close = uc.library[].get_function[NoneType]("ulocbld_close" + uc.suffix)
    var begin = uc.library[].get_function[NoneType]("ulocbld_setLocale" + uc.suffix)
    var builder = create()
    if builder == 0:
        raise invalid("Locale option allocation")
    try:
        # ICU needs the address of locale for the call.
        begin(builder, locale.as_bytes().unsafe_ptr(), bytes_for(locale))
        _set(uc, builder, key, value)
        return _build(uc, builder)
    finally:
        close(builder)


def nativeOptions(
    service: NativeIntl, locale: String, var name: Optional[String], var numbers: Optional[String],
    var cycle: Optional[String]
) raises -> String:
    var id = to_id(service.get().uc, locale)
    if name:
        id = nativeOverride(service, id, "ca", name.value())
    if numbers:
        id = nativeOverride(service, id, "nu", numbers.value())
    if cycle:
        id = nativeOverride(service, id, "hc", cycle.value())
    return id^


def nativeSystem(service: NativeIntl, locale: String) raises -> String:
    ref lib = service.get()
    var open = lib.data.get_function[Int]("unumsys_open" + lib.uc.suffix)
    var close = lib.data.get_function[NoneType]("unumsys_close" + lib.uc.suffix)
    var read = lib.data.get_function[Int]("unumsys_getName" + lib.uc.suffix)
    var id = terminated(locale)
    var status = Int32(0)
    # ICU needs the address of id for the call.
    var address = open(id.as_bytes().unsafe_ptr(), Pointer(to=status))
    checked(status, "Numbering system")
    if not address:
        raise invalid("Numbering system allocation")
    try:
        var name = read(address)
        if not name:
            raise invalid("Missing numbering system")
        return copied(name)
    finally:
        close(address)
