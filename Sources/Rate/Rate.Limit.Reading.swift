extension Rate.Limit {
    @usableFromInline
    struct Reading {
        @usableFromInline
        let admitted: Bool

        @usableFromInline
        let changed: Bool

        @usableFromInline
        let remaining: Int

        @usableFromInline
        let full: Int128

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
