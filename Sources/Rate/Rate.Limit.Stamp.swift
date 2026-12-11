extension Rate.Limit {
    @usableFromInline
    struct Stamp: Sendable {
        @usableFromInline
        var instant: Int128

        @usableFromInline
        var part: Int64

        @inlinable
        init(instant: Int128, part: Int64 = 0) {
            self.instant = instant
            self.part = part
        }
    }
}
