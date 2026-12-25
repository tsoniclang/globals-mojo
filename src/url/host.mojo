# The ASCII form of a domain by UTS 46, from libidn2. The design is docs/lld/url.md.

from std.ffi import OwnedDLHandle, RTLD

# The flags of idn2: normalize to NFC, and UTS 46 without the transitional mappings.
comptime _FLAGS: Int32 = 1 | 8


def nativeDomainToAscii(domain: String) raises -> Optional[String]:
    var library = OwnedDLHandle("libidn2.so.0", RTLD.NOW | RTLD.NODELETE)
    var input = domain
    var output = Optional[Pointer[UInt8, MutUntrackedOrigin]]()
    var convert = library.get_function[Int32]("idn2_to_ascii_8z")
    var status = convert(input.as_c_string_span(), Pointer(to=output), _FLAGS)
    if status != 0 or not output:
        return None
    var result = String(unsafe_from_utf8_ptr=output.value())
    var release = library.get_function[NoneType]("idn2_free")
    release(output.value())
    return result^
