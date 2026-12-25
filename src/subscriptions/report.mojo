from tsonic_runtime.fault import Failure
from tsonic_runtime.loop import Handler, Loop


@fieldwise_init
struct Uncaught(Handler, not Deinitable):
    var text: Optional[String]

    def call(mut self, mut loop: Loop) raises Failure -> Optional[UInt64]:
        raise Failure(self.text.take(), "event listener")

    def end(deinit self, mut loop: Loop) raises Failure:
        if self.text:
            raise Failure(self.text.take(), "event listener")


def nativeReport(mut loop: Loop, text: String):
    _ = loop.call(0, Uncaught(text.copy()))
