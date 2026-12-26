from .icu import ICU, NativeIntl, bytes_for, checked, invalid, size_for
from .tags import canonical, locale_text, to_id, to_tag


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
    ref uc = state.get().uc
    var create = uc.library[].get_function[Int]("ulocale_openForLocaleID" + uc.suffix)
    var close = uc.library[].get_function[NoneType]("ulocale_close" + uc.suffix)
    var read = uc.library[].get_function[Int32]("ulocale_getUnicodeKeywordValue" + uc.suffix)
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
