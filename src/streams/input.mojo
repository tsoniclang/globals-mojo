# An input remains owned until its codec needs more, finishes or fails.
struct CodecInput(Defaultable, Movable):
    var data: List[UInt8]
    var offset: Int
    var final: Bool
    var pending: Bool
    var ended: Bool
    var failure: String

    def __init__(out self):
        self.data = []
        self.offset = 0
        self.final = False
        self.pending = False
        self.ended = False
        self.failure = ""

    def ready(self) raises -> Bool:
        if self.failure:
            raise Error(self.failure)
        return self.pending

    def put(mut self, var data: List[UInt8], finish: Bool) raises:
        if self.ready():
            raise Error("Still processing the previous input")
        if self.ended:
            if data:
                self.fail("Unexpected bytes after compressed data")
                raise Error(self.failure)
            return
        self.data = data^
        self.offset = 0
        self.final = finish
        self.pending = finish or len(self.data) > 0

    def consumed(mut self, ended: Bool):
        self.data = []
        self.pending = False
        self.ended = ended

    def fail(mut self, message: String):
        self.failure = message
        self.consumed(True)
