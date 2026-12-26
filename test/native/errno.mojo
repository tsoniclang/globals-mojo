from std.sys.info import CompilationTarget
from src.system.errno import (
    EAGAIN, EWOULDBLOCK, ELOOP, EOPNOTSUPP, ENOTSUP, ENOSYS, code_name, errno_count, errno_row
)


def main() raises:
    if EAGAIN != EWOULDBLOCK or code_name(EAGAIN) != "EAGAIN":
        raise Error("would block")
    if code_name(ELOOP) != "ELOOP" or code_name(ENOSYS) != "ENOSYS":
        raise Error("error constants")
    if code_name(ENOTSUP) != "ENOTSUP":
        raise Error("unsupported")
    comptime if CompilationTarget.is_linux():
        if EOPNOTSUPP != ENOTSUP:
            raise Error("Linux unsupported aliases")
    else:
        if EOPNOTSUPP == ENOTSUP or code_name(EOPNOTSUPP) != "EOPNOTSUPP":
            raise Error("macOS unsupported operations")
    for i in range(errno_count()):
        var row = errno_row(i)
        print(row[0], row[1])
