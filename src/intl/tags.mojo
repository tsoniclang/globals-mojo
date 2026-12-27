from std.collections import Set
from .icu import NativeIntl, ICU, checked, bytes_for, size_for, invalid, terminated
from ..text.cstring import copied
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var uloc_toLanguageTag: Call[Int32]
    var uloc_forLanguageTag: Call[Int32]
    var uloc_getAvailable: Call[Int]
    var uloc_countAvailable: Call[Int32]
    var uloc_getDefault: Call[Int]
    var ulocbld_buildLocaleID: Call[Int32]
    var ulocbld_setUnicodeLocaleKeyword: Call[NoneType]
    var ulocbld_open: Call[Int]
    var ulocbld_close: Call[NoneType]
    var ulocbld_setLocale: Call[NoneType]
    var unumsys_open: Call[Int]
    var unumsys_close: Call[NoneType]
    var unumsys_getName: Call[Int]
    var uloc_getBaseName: Call[Int32]
    var uloc_getLanguage: Call[Int32]
    var uloc_getScript: Call[Int32]
    var uloc_getCountry: Call[Int32]
    var uloc_getParent: Call[Int32]
    var uloc_addLikelySubtags: Call[Int32]
    var uloc_minimizeSubtags: Call[Int32]
    var uloc_canonicalize: Call[Int32]
    var ulocbld_setLanguage: Call[NoneType]
    var ulocbld_setScript: Call[NoneType]
    var ulocbld_setRegion: Call[NoneType]

    def __init__(out self) raises:
        ref lib = installed()
        self.uloc_toLanguageTag = lib.uc.library[].get_function[Int32]("uloc_toLanguageTag" + lib.uc.suffix)
        self.uloc_forLanguageTag = lib.uc.library[].get_function[Int32]("uloc_forLanguageTag" + lib.uc.suffix)
        self.uloc_getAvailable = lib.uc.library[].get_function[Int]("uloc_getAvailable" + lib.uc.suffix)
        self.uloc_countAvailable = lib.uc.library[].get_function[Int32]("uloc_countAvailable" + lib.uc.suffix)
        self.uloc_getDefault = lib.uc.library[].get_function[Int]("uloc_getDefault" + lib.uc.suffix)
        self.ulocbld_buildLocaleID = lib.uc.library[].get_function[Int32]("ulocbld_buildLocaleID" + lib.uc.suffix)
        self.ulocbld_setUnicodeLocaleKeyword = lib.uc.library[].get_function[NoneType]("ulocbld_setUnicodeLocaleKeyword" + lib.uc.suffix)
        self.ulocbld_open = lib.uc.library[].get_function[Int]("ulocbld_open" + lib.uc.suffix)
        self.ulocbld_close = lib.uc.library[].get_function[NoneType]("ulocbld_close" + lib.uc.suffix)
        self.ulocbld_setLocale = lib.uc.library[].get_function[NoneType]("ulocbld_setLocale" + lib.uc.suffix)
        self.unumsys_open = lib.data.get_function[Int]("unumsys_open" + lib.uc.suffix)
        self.unumsys_close = lib.data.get_function[NoneType]("unumsys_close" + lib.uc.suffix)
        self.unumsys_getName = lib.data.get_function[Int]("unumsys_getName" + lib.uc.suffix)
        self.uloc_getBaseName = lib.uc.library[].get_function[Int32]("uloc_getBaseName" + lib.uc.suffix)
        self.uloc_getLanguage = lib.uc.library[].get_function[Int32]("uloc_getLanguage" + lib.uc.suffix)
        self.uloc_getScript = lib.uc.library[].get_function[Int32]("uloc_getScript" + lib.uc.suffix)
        self.uloc_getCountry = lib.uc.library[].get_function[Int32]("uloc_getCountry" + lib.uc.suffix)
        self.uloc_getParent = lib.uc.library[].get_function[Int32]("uloc_getParent" + lib.uc.suffix)
        self.uloc_addLikelySubtags = lib.uc.library[].get_function[Int32]("uloc_addLikelySubtags" + lib.uc.suffix)
        self.uloc_minimizeSubtags = lib.uc.library[].get_function[Int32]("uloc_minimizeSubtags" + lib.uc.suffix)
        self.uloc_canonicalize = lib.uc.library[].get_function[Int32]("uloc_canonicalize" + lib.uc.suffix)
        self.ulocbld_setLanguage = lib.uc.library[].get_function[NoneType]("ulocbld_setLanguage" + lib.uc.suffix)
        self.ulocbld_setScript = lib.uc.library[].get_function[NoneType]("ulocbld_setScript" + lib.uc.suffix)
        self.ulocbld_setRegion = lib.uc.library[].get_function[NoneType]("ulocbld_setRegion" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


def locale_text(uc: ICU, name: String, text: String) raises -> String:
    ref calls = once["icu_tags"](_load)[]
    var convert = calls.uloc_canonicalize
    if name == "uloc_getBaseName":
        convert = calls.uloc_getBaseName
    if name == "uloc_getLanguage":
        convert = calls.uloc_getLanguage
    if name == "uloc_getScript":
        convert = calls.uloc_getScript
    if name == "uloc_getCountry":
        convert = calls.uloc_getCountry
    if name == "uloc_getParent":
        convert = calls.uloc_getParent
    if name == "uloc_addLikelySubtags":
        convert = calls.uloc_addLikelySubtags
    if name == "uloc_minimizeSubtags":
        convert = calls.uloc_minimizeSubtags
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
    ref calls = once["icu_tags"](_load)[]
    var convert = calls.uloc_toLanguageTag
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
    ref calls = once["icu_tags"](_load)[]
    var read = calls.uloc_forLanguageTag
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
    ref calls = once["icu_tags"](_load)[]
    var requested = canonical_list(uc, tags)
    var available = calls.uloc_getAvailable
    var count = calls.uloc_countAvailable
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
    var current = calls.uloc_getDefault
    var fallback = current()
    if not fallback:
        raise invalid("Missing default locale")
    return to_tag(uc, copied(fallback))


def _build(uc: ICU, builder: Int) raises -> String:
    ref calls = once["icu_tags"](_load)[]
    var finish = calls.ulocbld_buildLocaleID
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
    ref calls = once["icu_tags"](_load)[]
    if not value or "\0" in value:
        raise invalid("Invalid locale option")
    if key == "Language" or key == "Script" or key == "Region":
        var set = calls.ulocbld_setRegion
        if key == "Language":
            set = calls.ulocbld_setLanguage
        if key == "Script":
            set = calls.ulocbld_setScript
        # The native calls borrow addresses from live storage (value, key).
        set(builder, value.as_bytes().unsafe_ptr(), bytes_for(value))
    else:
        var put = calls.ulocbld_setUnicodeLocaleKeyword
        put(builder, key.as_bytes().unsafe_ptr(), bytes_for(key), value.as_bytes().unsafe_ptr(), bytes_for(value))


def nativeOverride(state: NativeIntl, locale: String, key: String, value: String) raises -> String:
    ref calls = once["icu_tags"](_load)[]
    ref uc = state.get().uc
    var create = calls.ulocbld_open
    var close = calls.ulocbld_close
    var begin = calls.ulocbld_setLocale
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
    ref calls = once["icu_tags"](_load)[]
    var open = calls.unumsys_open
    var close = calls.unumsys_close
    var read = calls.unumsys_getName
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
