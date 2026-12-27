from src.intl.icu import Services, ICU, common
from src.url.host import DomainState, nativeDomainToAscii, nativeDomainToUnicode


def show(mut state: DomainState, uc: ICU, name: String) raises:
    var result = nativeDomainToAscii(state, uc, name)
    if not result:
        print("null")
        return
    var ascii = result.take()
    var decoded = nativeDomainToUnicode(state, uc, ascii)
    print(ascii, decoded.value() if decoded else ascii)


def main() raises:
    var state = DomainState()
    var services = Services()
    var uc = common(services)
    show(state, uc, "Bücher.example")
    show(state, uc, "ＥＸＡＭＰＬＥ.com")
    show(state, uc, "faß.de")
    show(state, uc, "例え.テスト")
    show(state, uc, "xn--bcher-kva.de")
    show(state, uc, "xn--a.ß.de")
    show(state, uc, "💡.com")
    show(state, uc, "ς.gr")
    show(state, uc, "ab--é.de")
    show(state, uc, "-é-.de")
    show(state, uc, "مثال1١")
    show(state, uc, "a‌b.com")
    show(state, uc, String("é") + String("z") * 130 + ".test")
