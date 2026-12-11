public import Cardinal

extension Rate.Limit {
    public struct Backoff: Hashable, Sendable {
        public let first: Duration

        public let ceiling: Duration

        public init(first: Duration, ceiling: Duration) throws(Rate.Limit.Error) {
            guard first > .zero else { throw .nonpositive }
            guard ceiling >= first else { throw .inverted }
            self.first = first
            self.ceiling = ceiling
        }
    }
}

extension Rate.Limit.Backoff {
    public func delay(after strikes: Cardinal) -> Duration {
        guard strikes > .zero else { return .zero }
        let doublings = Int(clamping: strikes) - 1
        guard doublings < 126 else { return ceiling }
        let scaled = first.attoseconds.multipliedReportingOverflow(by: Int128(1) << Int128(doublings))
        return scaled.overflow ? ceiling : min(Duration(attoseconds: scaled.partialValue), ceiling)
    }
}
