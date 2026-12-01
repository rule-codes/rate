public import Cardinal

extension Rate.Limit {
    /// One key's state under several limits at once: a plain value its owner keeps, with no lock and no clock.
    ///
    /// It holds one instant for each limit and one more for a hold, whatever the key has done, so its size
    /// never grows. A decision is a function of this value, the cost and the instant only.
    public struct State<Instant: InstantProtocol>: Sendable where Instant.Duration == Duration {
        /// The limits the key is under. An attempt is admitted only when every one of them admits it.
        public let limits: [Rate.Limit]

        /// How strikes hold the key, if they do.
        public let backoff: Backoff?

        /// The instant the stamps count from: the first one seen.
        @usableFromInline
        var origin: Instant?

        /// The instant the key is held until, then one stamp for each limit; none until the origin is known.
        @usableFromInline
        var stamps: [Stamp] = []

        public init(_ limits: [Rate.Limit], backoff: Backoff? = nil) {
            self.limits = limits
            self.backoff = backoff
        }
    }
}

extension Rate.Limit.State {
    /// Decides whether `cost` units may happen at `instant`, and consumes them from every limit if so. A
    /// refusal consumes from none. A cost of nothing is always admitted while the key is not held, and only
    /// reads.
    @inlinable
    public mutating func attempt(_ cost: Cardinal = .one, at instant: Instant) -> Rate.Limit.Decision<Instant> {
        let origin = start(at: instant)
        let now = origin.duration(to: instant).attoseconds
        let reading = Rate.Limit.decide(Int(clamping: cost), at: now, under: limits, in: &stamps, from: 0)
        return Rate.Limit.Decision(reading, from: origin, unlimited: limits.isEmpty)
    }

    /// Refuses every attempt before `instant`, as a server's `Retry-After` asks. A hold never shortens one that
    /// lasts longer.
    @inlinable
    public mutating func hold(until instant: Instant, at now: Instant) {
        let origin = start(at: now)
        let (until, now) = (origin.duration(to: instant).attoseconds, origin.duration(to: now).attoseconds)
        _ = Rate.Limit.bar(until: until, at: now, under: backoff, in: &stamps, from: 0)
    }

    /// Counts one more failure at `instant` and holds the key for the backoff's delay after that many. It gives
    /// the instant the key is held until. Traps for a state with no backoff.
    @inlinable
    @discardableResult
    public mutating func penalise(at instant: Instant) -> Instant {
        guard let backoff else { preconditionFailure("a state with no backoff has no penalties") }
        let origin = start(at: instant)
        let until = Rate.Limit.strike(at: origin.duration(to: instant).attoseconds, under: backoff, in: &stamps, from: 0)
        return origin.advanced(by: Duration(attoseconds: until))
    }

    /// Forgets the key's strikes, as after a success. A hold that still runs stays.
    @inlinable
    public mutating func forgive() {
        if !stamps.isEmpty { stamps[0].part = 0 }
    }

    /// The origin, which is `instant` if this is the first one seen.
    @inlinable
    mutating func start(at instant: Instant) -> Instant {
        if let origin { return origin }
        origin = instant
        stamps = Array(repeating: Rate.Limit.Stamp(instant: 0), count: limits.count + 1)
        return instant
    }
}
