public import Cardinal

extension Rate.Limit {
    public struct State<Instant: InstantProtocol>: Sendable where Instant.Duration == Duration {
        public let limits: [Rate.Limit]

        public let backoff: Backoff?

        @usableFromInline
        var origin: Instant?

        @usableFromInline
        var stamps: [Stamp] = []

        public init(_ limits: [Rate.Limit], backoff: Backoff? = nil) {
            self.limits = limits
            self.backoff = backoff
        }
    }
}

extension Rate.Limit.State {
    @inlinable
    public mutating func attempt(_ cost: Cardinal = .one, at instant: Instant) -> Rate.Limit.Decision<Instant> {
        let origin = start(at: instant)
        let now = origin.duration(to: instant).attoseconds
        let reading = Rate.Limit.decide(Int(clamping: cost), at: now, under: limits, in: &stamps, from: 0)
        return Rate.Limit.Decision(reading, from: origin, unlimited: limits.isEmpty)
    }

    @inlinable
    public mutating func hold(until instant: Instant, at now: Instant) {
        let origin = start(at: now)
        let (until, now) = (origin.duration(to: instant).attoseconds, origin.duration(to: now).attoseconds)
        _ = Rate.Limit.bar(until: until, at: now, under: backoff, in: &stamps, from: 0)
    }

    @inlinable
    @discardableResult
    public mutating func penalise(at instant: Instant) -> Instant {
        guard let backoff else { preconditionFailure("a state with no backoff has no penalties") }
        let origin = start(at: instant)
        let until = Rate.Limit.strike(at: origin.duration(to: instant).attoseconds, under: backoff, in: &stamps, from: 0)
        return origin.advanced(by: Duration(attoseconds: until))
    }

    @inlinable
    public mutating func forgive() {
        if !stamps.isEmpty { stamps[0].part = 0 }
    }

    @inlinable
    mutating func start(at instant: Instant) -> Instant {
        if let origin { return origin }
        origin = instant
        stamps = Array(repeating: Rate.Limit.Stamp(instant: 0), count: limits.count + 1)
        return instant
    }
}
