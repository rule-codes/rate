extension Rate.Limit {
    /// A decision before it is told in its owner's instants: its instants are attoseconds from the owner's
    /// origin.
    @usableFromInline
    struct Reading {
        @usableFromInline
        let admitted: Bool

        /// Whether the decision changed a stamp.
        @usableFromInline
        let changed: Bool

        @usableFromInline
        let remaining: Int

        @usableFromInline
        let full: Int128

        /// For a refusal, the first instant that admits it; nil when none does.
        @usableFromInline
        let retry: Int128?

        @inlinable
        init(admitted: Bool, changed: Bool, remaining: Int, full: Int128, retry: Int128?) {
            self.admitted = admitted
            self.changed = changed
            self.remaining = remaining
            self.full = full
            self.retry = retry
        }
    }
}
