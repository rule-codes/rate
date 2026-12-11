public import Cardinal

extension Rate.Limit {
    public struct Table<Key: Hashable, Instant: InstantProtocol> where Instant.Duration == Duration {
        public let limits: [Rate.Limit]

        public let backoff: Backoff?

        @usableFromInline
        let horizon: Duration

        @usableFromInline
        var index: [Key: Int] = [:]

        @usableFromInline
        var stamps: [Stamp] = []

        @usableFromInline
        var former: [Key: Int] = [:]

        @usableFromInline
        var relics: [Stamp] = []

        @usableFromInline
        var carried = 0

        @usableFromInline
        var origin: Instant?

        @usableFromInline
        var latest: Int128 = 0

        @usableFromInline
        var due: Int128

        public init(_ limits: [Rate.Limit], backoff: Backoff? = nil) {
            self.limits = limits
            self.backoff = backoff
            self.horizon = max(limits.map { $0.recovery }.max() ?? .zero, (backoff?.ceiling ?? .zero) * 2)
            self.due = horizon.attoseconds
        }
    }
}

extension Rate.Limit.Table: Sendable where Key: Sendable {}

extension Rate.Limit.Table {
    @inlinable
    public mutating func attempt(_ cost: Cardinal = .one, for key: Key, at instant: Instant) -> Rate.Limit.Decision<Instant> {
        let (origin, now) = settle(instant)
        let limits = limits
        let reading = update(key, at: now) { stamps, offset in
            let reading = Rate.Limit.decide(Int(clamping: cost), at: now, under: limits, in: &stamps, from: offset)
            return (reading, reading.changed)
        }
        return Rate.Limit.Decision(reading, from: origin, unlimited: limits.isEmpty)
    }

    @inlinable
    public mutating func hold(_ key: Key, until instant: Instant, at now: Instant) {
        let (origin, now) = settle(now)
        let until = origin.duration(to: instant).attoseconds
        let backoff = backoff
        let held = update(key, at: now) { stamps, offset in
            let changed = Rate.Limit.bar(until: until, at: now, under: backoff, in: &stamps, from: offset)
            return (changed, changed)
        }
        if held { due = max(due, until + (backoff?.ceiling.attoseconds ?? 0)) }
    }

    @inlinable
    @discardableResult
    public mutating func penalise(_ key: Key, at instant: Instant) -> Instant {
        guard let backoff else { preconditionFailure("a table with no backoff has no penalties") }
        let (origin, now) = settle(instant)
        let until = update(key, at: now) { stamps, offset in
            (Rate.Limit.strike(at: now, under: backoff, in: &stamps, from: offset), true)
        }
        return origin.advanced(by: Duration(attoseconds: until))
    }

    @inlinable
    public mutating func forgive(_ key: Key) {
        update(key, at: latest) { stamps, offset in
            let struck = stamps[offset].part != 0
            stamps[offset].part = 0
            return ((), struck)
        }
    }

    @inlinable
    public var count: Int { index.count + former.count - carried }
}

extension Rate.Limit.Table {
    @inlinable
    var stride: Int { limits.count + 1 }

    @inlinable
    mutating func settle(_ instant: Instant) -> (origin: Instant, now: Int128) {
        guard let origin else {
            self.origin = instant
            return (instant, 0)
        }
        let now = max(latest, origin.duration(to: instant).attoseconds)
        latest = now
        if now >= due { turn(at: now) }
        return (origin, now)
    }

    @inlinable
    mutating func turn(at now: Int128) {
        former = index
        relics = stamps
        index = Dictionary(minimumCapacity: former.count)
        stamps = []
        stamps.reserveCapacity(relics.count)
        carried = 0
        due = now + horizon.attoseconds
    }

    @inlinable
    mutating func update<Result>(
        _ key: Key,
        at now: Int128,
        _ body: (inout [Rate.Limit.Stamp], Int) -> (result: Result, changed: Bool)
    ) -> Result {
        if let offset = index[key] { return body(&stamps, offset).result }
        let offset = stamps.count
        let old = former[key]
        if let old {
            stamps.append(contentsOf: relics[old..<old + stride])
        } else {
            stamps.append(contentsOf: repeatElement(Rate.Limit.Stamp(instant: now), count: stride))
        }
        let outcome = body(&stamps, offset)
        if outcome.changed {
            index[key] = offset
            if old != nil { carried += 1 }
        } else {
            stamps.removeLast(stride)
        }
        return outcome.result
    }
}
