public import Cardinal

extension Rate.Limit {
    /// The answer to "may this happen, at this cost, at this instant?", and why.
    public struct Decision<Instant: InstantProtocol>: Hashable, Sendable {
        /// Whether the attempt is admitted, and when to try again if not.
        public let verdict: Verdict<Instant>

        /// The units the key may still consume at the instant of the decision, after it: the least of what its
        /// limits leave, and `Cardinal.max` under no limit.
        public let remaining: Cardinal

        /// The first instant the key has every burst in full again, if it consumes nothing more.
        public let full: Instant

        /// A reading, told in the instants of the owner whose `origin` it counts from.
        @inlinable
        init(_ reading: Reading, from origin: Instant, unlimited: Bool) where Instant.Duration == Duration {
            self.verdict =
                if reading.admitted {
                    .admitted
                } else if let retry = reading.retry {
                    .refused(retry: origin.advanced(by: Duration(attoseconds: retry)))
                } else {
                    .impossible
                }
            self.remaining = unlimited ? .max : Cardinal(UInt(reading.remaining))
            self.full = origin.advanced(by: Duration(attoseconds: reading.full))
        }
    }
}

extension Rate.Limit.Decision {
    /// Whether the attempt may happen.
    @inlinable
    public var admitted: Bool {
        switch verdict {
        case .admitted: true
        case .refused, .impossible: false
        }
    }
}
