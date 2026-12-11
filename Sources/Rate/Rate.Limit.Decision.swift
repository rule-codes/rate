public import Cardinal

extension Rate.Limit {
    public struct Decision<Instant: InstantProtocol>: Hashable, Sendable {
        public let verdict: Verdict<Instant>

        public let remaining: Cardinal

        public let full: Instant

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
    @inlinable
    public var admitted: Bool {
        switch verdict {
        case .admitted: true
        case .refused, .impossible: false
        }
    }
}
