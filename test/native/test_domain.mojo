from src.url.host import DomainState, nativeDomainToAscii, nativeDomainToUnicode


def show(mut state: DomainState, name: String) raises:
    var result = nativeDomainToAscii(state, name)
    if not result:
        print("null")
        return
    var ascii = result.take()
    var decoded = nativeDomainToUnicode(state, ascii)
    print(ascii, decoded.value() if decoded else ascii)


def main() raises:
    var state = DomainState()
    show(state, "Bücher.example")
    show(state, "ＥＸＡＭＰＬＥ.com")
    show(state, "faß.de")
    show(state, "例え.テスト")
    show(state, "xn--bcher-kva.de")
    show(state, "xn--a.ß.de")
    show(state, "💡.com")
    show(state, "ς.gr")
    show(state, "ab--é.de")
    show(state, "-é-.de")
    show(state, "مثال1١")
    show(state, "a‌b.com")
    show(state, String("é") + String("z") * 130 + ".test")
