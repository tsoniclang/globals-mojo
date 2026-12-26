from std.ffi import OwnedDLHandle, RTLD
from src.system.libraries import icuuc
from src.intl.icu import ICU, Services, common, intl
from src.intl.lists import nativeList
from src.intl.parts import nativePartsText
from src.intl.numbers import nativeDecimal
from src.intl.display import nativeNames, nativeDisplay


def main() raises:
    var state = Services()
    var service = intl(state)
    ref uc = service.get().uc
    if not (common(state) is uc):
        raise Error("expected the selected Intl handle for URL")
    var domains = Services()
    var first = common(domains)
    var second = intl(domains)
    if first.major == uc.major and not (first is second.get().uc):
        raise Error("Intl opened its own copy of the same common library")

    var library = OwnedDLHandle(icuuc(uc.major), RTLD.NOW | RTLD.NODELETE)
    var accepted = False
    try:
        _ = ICU(library^, uc.major + 1)
        accepted = True
    except error:
        if String("u_getVersion_", uc.major + 1) not in String(error):
            raise error^
    if accepted:
        raise Error("accepted an ICU library under a wrong major version")
    var parts = Array[UInt8, 4](fill=0)
    var read = uc.library[].get_function[NoneType]("u_getVersion" + uc.suffix)
    read(parts.unsafe_ptr())
    var version = String(Int(parts[0]), ".", Int(parts[1]))
    if parts[2] or parts[3]:
        version += String(".", Int(parts[2]))
    if parts[3]:
        version += String(".", Int(parts[3]))
    print(version)
    var locales: List[String] = ["de-DE", "es-ES", "ar-EG", "ja-JP"]
    var inputs: List[String] = ["a", "b", "c"]
    for locale in locales:
        var names = nativeNames(service, locale, "long", "dialect")
        var country = nativeDisplay(names, "region", "code", "CA")
        if not country:
            raise Error("Missing country label")
        print(country.value())
        print(nativePartsText(nativeList(service, locale, "conjunction", "long", Span(inputs))))
        print(nativePartsText(nativeDecimal(service, locale, ".###", "12345.67")))
