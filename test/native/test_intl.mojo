from src.intl.icu import Services, intl
from src.intl.lists import nativeList
from src.intl.parts import nativePartsText
from src.intl.numbers import nativeDecimal
from src.intl.display import nativeNames, nativeDisplay


def main() raises:
    var state = Services()
    var service = intl(state)
    ref uc = service.get().uc
    var parts = Array[UInt8, 4](fill=0)
    var read = uc.library.get_function[NoneType]("u_getVersion" + uc.suffix)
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
