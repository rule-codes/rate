public import Cardinal

extension Rate.Limit {
    /// Many keys' states under the same limits: a plain value its owner keeps, with no lock and no clock, that
    /// forgets idle keys by itself.
    ///
    /// A key that owes nothing and is not held is the same as a key never seen, so it needs no state. The table
    /// keeps the keys of this span and of the one before, and a span lasts at least as long as any key takes
    /// to owe nothing again. Every key of the span before that was not consumed from since then owes nothing
    /// when the span ends, so the table lets them all go at once. Forgetting changes no decision, costs
    /// constant time for each key kept, and leaves the table holding only keys that consumed in the last two
    /// spans.
    ///
    /// A table never goes back in time: an instant before the latest it has seen is read as that latest.
    public struct Table<Key: Hashable, Instant: InstantProtocol> where Instant.Duration == Duration {
        /// The limits every key is under. An attempt is admitted only when every one of them admits it.
        public let limits: [Rate.Limit]

        /// How strikes hold a key, if they do.
        public let backoff: Backoff?

        /// How long a span lasts at least: no key consumed from before a span owes anything after it.
        @usableFromInline
        let horizon: Duration

        /// Where each key of this span has its stamps.
        @usableFromInline
        var index: [Key: Int] = [:]

        /// This span's stamps: for each key the instant it is held until, then one for each limit.
        @usableFromInline
        var stamps: [Stamp] = []

        /// Where each key of the span before has its stamps.
        @usableFromInline
        var former: [Key: Int] = [:]

        /// The stamps of the span before.
        @usableFromInline
        var relics: [Stamp] = []

        /// How many keys of the span before this span holds too.
        @usableFromInline
        var carried = 0

        /// The instant the stamps count from: the first one seen.
        @usableFromInline
        var origin: Instant?

        /// The latest instant seen, in attoseconds from the origin.
        @usableFromInline
        var latest: Int128 = 0

        /// The first instant this span may end, in attoseconds from the origin.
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
    /// Decides whether `cost` units may happen for `key` at `instant`, and consumes them from every limit if
    /// so. A refusal consumes from none. A cost of nothing is always admitted while the key is not held, and
    /// only reads.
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

    /// Refuses every attempt for `key` before `instant`, as a server's `Retry-After` asks. A hold never
    /// shortens one that lasts longer. No key is forgotten before the hold ends.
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

    /// Counts one more failure for `key` at `instant` and holds the key for the backoff's delay after that
    /// many. It gives the instant the key is held until. Traps for a table with no backoff.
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

    /// Forgets the strikes of `key`, as after a success. A hold that still runs stays.
    @inlinable
    public mutating func forgive(_ key: Key) {
        update(key, at: latest) { stamps, offset in
            let struck = stamps[offset].part != 0
            stamps[offset].part = 0
            return ((), struck)
        }
    }

    /// How many keys the table holds: at most those that consumed, were held or were struck in the last two
    /// spans.
    @inlinable
    public var count: Int { index.count + former.count - carried }
}

extension Rate.Limit.Table {
    /// The stamps one key takes.
    @inlinable
    var stride: Int { limits.count + 1 }

    /// The origin, and the instant a call happens at in attoseconds from it: never before an earlier call's,
    /// and after ending the span if it is due.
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

    /// Ends the span: the keys of the span before that this span does not hold are forgotten.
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

    /// Runs `body` on the stamps of `key`, which start at the offset it is given: this span's own, or a copy
    /// of the span before's, or new ones that owe nothing. Stamps that `body` did not change are not kept.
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
