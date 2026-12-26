from .icu import ICU, NativeIntl, bytes_for, checked, invalid, size_for
from .tags import canonical, locale_text, to_id, to_tag
from ..system.loader import service as once
from .icu import installed, Call


struct _Calls(Movable):
    var ulocale_openForLocaleID: Call[Int]
    var ulocale_close: Call[NoneType]
    var ulocale_getUnicodeKeywordValue: Call[Int32]

    def __init__(out self) raises:
        ref lib = installed()
        self.ulocale_openForLocaleID = lib.uc.library[].get_function[Int]("ulocale_openForLocaleID" + lib.uc.suffix)
        self.ulocale_close = lib.uc.library[].get_function[NoneType]("ulocale_close" + lib.uc.suffix)
        self.ulocale_getUnicodeKeywordValue = lib.uc.library[].get_function[Int32]("ulocale_getUnicodeKeywordValue" + lib.uc.suffix)


def _load() raises -> _Calls:
    return _Calls()


def nativeLocale(state: NativeIntl, tag: String) raises -> String:
    ref uc = state.get().uc
    return to_id(uc, canonical(uc, tag))


def nativeLocaleTag(state: NativeIntl, locale: String) raises -> String:
    return to_tag(state.get().uc, locale)


def nativeBase(state: NativeIntl, locale: String) raises -> String:
    ref uc = state.get().uc
    return to_tag(uc, locale_text(uc, "uloc_getBaseName", locale))


def nativeLanguage(state: NativeIntl, locale: String) raises -> String:
    var name = locale_text(state.get().uc, "uloc_getLanguage", locale)
    if not name:
        return "und"
    return name^


def nativeScript(state: NativeIntl, locale: String) raises -> Optional[String]:
    var name = locale_text(state.get().uc, "uloc_getScript", locale)
    if not name:
        return None
    return name^


def nativeRegion(state: NativeIntl, locale: String) raises -> Optional[String]:
    var name = locale_text(state.get().uc, "uloc_getCountry", locale)
    if not name:
        return None
    return name^


def nativeLikely(state: NativeIntl, locale: String, add: Bool) raises -> String:
    ref uc = state.get().uc
    var action = String("uloc_addLikelySubtags") if add else String("uloc_minimizeSubtags")
    return to_tag(uc, locale_text(uc, action, locale))


def nativeKeyword(state: NativeIntl, locale: String, key: String) raises -> Optional[String]:
    ref calls = once["icu_locale"](_load)[]
    var create = calls.ulocale_openForLocaleID
    var close = calls.ulocale_close
    var read = calls.ulocale_getUnicodeKeywordValue
    var status = Int32(0)
    # The native calls borrow addresses from live storage (locale, key, result).
    var id = create(locale.as_bytes().unsafe_ptr(), bytes_for(locale), Pointer(to=status))
    checked(status, "Invalid locale ID")
    if not id:
        raise invalid("Locale allocation")
    try:
        var length = read(id, key.as_bytes().unsafe_ptr(), bytes_for(key), Int(0), Int32(0), Pointer(to=status))
        # For a valid Unicode key ICU reports U_ILLEGAL_ARGUMENT_ERROR when absent.
        if length == 0 and status <= 1:
            return None
        var result = String()
        result.resize(size_for(status, length, "Invalid locale field"))
        status = 0
        length = read(id, key.as_bytes().unsafe_ptr(), bytes_for(key), result.unsafe_ptr_mut(),
                      Int32(result.byte_length()), Pointer(to=status))
        checked(status, "Invalid locale field")
        result.resize(Int(length))
        return result^
    finally:
        close(id)
