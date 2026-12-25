# Domains outside of ASCII.

from src.url.host import nativeDomainToAscii


def show(name: String) raises:
    var result = nativeDomainToAscii(name)
    print(result.value() if result else String("null"))


def main() raises:
    show("Bücher.example")
    show("ＥＸＡＭＰＬＥ.com")
    show("faß.de")
    show("例え.テスト")
    show("xn--bcher-kva.de")
    show("xn--a.com")
