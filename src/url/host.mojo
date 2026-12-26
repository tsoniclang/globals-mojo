# Nontransitional IDNA processing of the complete domain with Bidi and ContextJ checks.
from ..intl.icu import ICU
from ..intl.icu import Call, installed, primary, versioned


struct _Calls(Movable):
    var uidna_close: Call[NoneType]
    var uidna_openUTS46: Call[Int]
    var uidna_nameToUnicodeUTF8: Call[Int32]
    var uidna_nameToASCII_UTF8: Call[Int32]

    def __init__(out self, ref[ImmUntrackedOrigin] uc: ICU) raises:
        self.uidna_close = uc.library[].get_function[NoneType]("uidna_close" + uc.suffix)
        self.uidna_openUTS46 = uc.library[].get_function[Int]("uidna_openUTS46" + uc.suffix)
        self.uidna_nameToUnicodeUTF8 = uc.library[].get_function[Int32]("uidna_nameToUnicodeUTF8" + uc.suffix)
        self.uidna_nameToASCII_UTF8 = uc.library[].get_function[Int32]("uidna_nameToASCII_UTF8" + uc.suffix)


def _common() raises -> _Calls:
    return _Calls(primary())


def _paired() raises -> _Calls:
    return _Calls(installed().uc)


comptime _OPTIONS = UInt32(4 | 8 | 16 | 32)
# Empty label, DNS lengths, leading and trailing hyphen, hyphens at positions 3 and 4.
comptime _IGNORED = UInt32(1 | 2 | 4 | 8 | 16 | 32)
comptime _OVERFLOW = Int32(15)


struct _Service(Movable):
    var address: Int
    var calls: Pointer[_Calls, ImmUntrackedOrigin]

    def __init__(out self, icu: ICU) raises:
        self.calls = versioned["host"](icu, _common, _paired)
        var create = self.calls[].uidna_openUTS46
        var status = Int32(0)
        var address = create(_OPTIONS, Pointer(to=status))
        if status > 0 or address == 0:
            raise Error(String("ERR_ICU: uidna_openUTS46 ", status))
        self.address = address

    def __deinit__(deinit self):
        self.calls[].uidna_close(self.address)

    def convert(self, domain: String, unicode: Bool) raises -> Optional[String]:
        var convert = self.calls[].uidna_nameToUnicodeUTF8 if unicode else self.calls[].uidna_nameToASCII_UTF8
        var count = domain.byte_length()
        if count > 2147483647:
            raise Error("ERR_OUT_OF_RANGE: ICU names must fit in a signed 32-bit byte count")
        var capacity = max(count, 128)
        while True:
            var output = String()
            output.resize(capacity)
            # UIDNAInfo has a 16-bit size, two zero flags, the error bits and two reserved words.
            var info = Array[UInt32, 4](fill=0)
            info[0] = 16
            var status = Int32(0)
            # The native calls borrow addresses from live storage (domain, output, info).
            var size = convert(self.address, domain.as_bytes().unsafe_ptr(), Int32(count),
                               output.unsafe_ptr_mut(), Int32(capacity), info.unsafe_ptr(), Pointer(to=status))
            if status == _OVERFLOW and Int(size) > capacity:
                capacity = Int(size)
                continue
            if status > 0:
                var symbol = String("uidna_nameToUnicodeUTF8" if unicode else "uidna_nameToASCII_UTF8")
                raise Error(String("ERR_ICU: ", symbol, " ", status))
            if (info[1] & ~_IGNORED) != 0:
                return None
            output.resize(Int(size))
            return output^


struct DomainState(Defaultable, Movable):
    var service: Optional[_Service]

    def __init__(out self):
        self.service = None

    def convert(mut self, uc: ICU, domain: String, unicode: Bool) raises -> Optional[String]:
        if not self.service:
            self.service = _Service(uc.copy())
        return self.service.value().convert(domain, unicode)


def nativeDomainToAscii(mut state: DomainState, uc: ICU, domain: String) raises -> Optional[String]:
    return state.convert(uc, domain, False)


def nativeDomainToUnicode(mut state: DomainState, uc: ICU, domain: String) raises -> Optional[String]:
    return state.convert(uc, domain, True)
