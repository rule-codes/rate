extension Rate.Limit {
    /// All a key's state under one limit: the instant its debt is paid, to a fraction of an attosecond.
    ///
    /// The instant is in attoseconds from its owner's origin, and the debt is paid `part` grains after it, a
    /// grain being one attosecond divided by the limit's units, so `part` is below those units. This is the
    /// generic cell rate algorithm's theoretical arrival time, kept exact for a rate whose units do not come a
    /// whole number of attoseconds apart. A stamp that is not after now owes nothing, whatever it holds.
    ///
    /// A key's first stamp is not a limit's: its instant is the one the key is held until, and its part counts
    /// the key's strikes.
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
