public import Cardinal

extension Rate.Limit {
    /// A penalty that doubles: how long a key is held after each failure in a row, for sign-in and the like.
    ///
    /// The first strike holds a key for `first`, each further one for twice as long, up to `ceiling`. A key's
    /// strikes are forgotten once it has been free for `ceiling`, or when it is forgiven.
    public struct Backoff: Hashable, Sendable {
        /// How long the first strike holds a key.
        public let first: Duration

        /// The longest any strike holds a key, and how long a key stays free before its strikes are forgotten.
        public let ceiling: Duration

        /// Fails with `.nonpositive` unless `first` is above zero, and with `.inverted` when `ceiling` is below
        /// `first`.
        public init(first: Duration, ceiling: Duration) throws(Rate.Limit.Error) {
            guard first > .zero else { throw .nonpositive }
            guard ceiling >= first else { throw .inverted }
            self.first = first
            self.ceiling = ceiling
        }
    }
}

extension Rate.Limit.Backoff {
    /// How long the strike that makes `strikes` in a row holds a key: nothing for none, `first` for one, twice
    /// that for each one more, and never above `ceiling`.
    public func delay(after strikes: Cardinal) -> Duration {
        guard strikes > .zero else { return .zero }
        let doublings = Int(clamping: strikes) - 1
        guard doublings < 126 else { return ceiling }
        let scaled = first.attoseconds.multipliedReportingOverflow(by: Int128(1) << Int128(doublings))
        return scaled.overflow ? ceiling : min(Duration(attoseconds: scaled.partialValue), ceiling)
    }
}
