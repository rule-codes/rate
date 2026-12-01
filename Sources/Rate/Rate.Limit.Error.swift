extension Rate.Limit {
    public enum Error: Swift.Error, Hashable, Sendable {
        /// A count, a period, a burst or a first delay of zero or less.
        case nonpositive
        /// A limit too large to keep exactly: a count or a burst above `Int.max`, or a burst that lasts more
        /// attoseconds than 125 bits count.
        case overflow
        /// A backoff whose ceiling is below its first delay.
        case inverted
    }
}
