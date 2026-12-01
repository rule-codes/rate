public import Cardinal
import Rational

extension Rate {
    /// A bound on how much may happen over time: a steady rate, and a burst on top of it.
    ///
    /// Over any stretch of time of length `t`, a key under this limit is admitted at most `rate × t + burst`
    /// units, exactly. The burst is also the most one instant admits, and what a key that was idle long enough
    /// has again. The limit is the generic cell rate algorithm with its arithmetic kept exact: nothing is a
    /// window, so no edge lets a key spend twice.
    public struct Limit: Hashable, Sendable {
        /// The units each `span` gives back, in lowest terms with it.
        @usableFromInline
        let units: Int128

        /// The attoseconds the `units` are counted over.
        @usableFromInline
        let span: Int128

        /// The burst, in units.
        @usableFromInline
        let most: Int128

        /// The debt a spent burst leaves, in grains: attoseconds times `units`.
        @usableFromInline
        let window: Int128

        /// `count` units in every `period`, and `burst` at once; `burst` is `count` unless said. Fails with
        /// `.nonpositive` unless all three are above zero, and with `.overflow` when the count or the burst is
        /// above `Int.max`, or `burst` periods are more attoseconds than 125 bits count.
        public init(_ count: Cardinal, per period: Duration, burst: Cardinal? = nil) throws(Error) {
            let most = burst ?? count
            guard count > .zero, period > .zero, most > .zero else { throw .nonpositive }
            guard let units = Int(exactly: count), let ceiling = Int(exactly: most) else { throw .overflow }
            let common = Self.divisor(Int128(units), period.attoseconds)
            let span = period.attoseconds / common
            let window = span.multipliedReportingOverflow(by: Int128(ceiling))
            guard !window.overflow, window.partialValue <= Int128.max / 4 else { throw .overflow }
            self.units = Int128(units) / common
            self.span = span
            self.most = Int128(ceiling)
            self.window = window.partialValue
        }
    }
}

extension Rate.Limit {
    /// The most one instant admits, and what a key that was idle long enough has again.
    public var burst: Cardinal { Cardinal(UInt(most)) }

    /// The steady rate, in units a second.
    public var rate: Rate {
        do throws(Rate.Error) {
            return try Rate(Integer(units) * 1_000_000_000_000_000_000, per: Integer(span))
        } catch {
            preconditionFailure("a limit's rate is positive")
        }
    }

    /// How long a key that spent its whole burst waits until it has all of it again, to the attosecond above.
    public var recovery: Duration { Duration(attoseconds: (window + units - 1) / units) }
}

extension Rate.Limit {
    /// The greatest number that divides both, by Euclid; both are positive.
    static func divisor(_ first: Int128, _ second: Int128) -> Int128 {
        var (larger, smaller) = (first, second)
        while smaller != 0 { (larger, smaller) = (smaller, larger % smaller) }
        return larger
    }

    /// `value`, which is not negative, in whole attoseconds: divided by `units` and rounded down.
    @inlinable
    func whole(_ value: Int128) -> Int128 { units == 1 ? value : value / units }

    /// The stamp a new cost is added to, and how many attoseconds after `now` it is: the key's own stamp while
    /// it still owes, and `now` itself once it owes nothing.
    @inlinable
    func base(_ stamp: Stamp, at now: Int128) -> (stamp: Stamp, lead: Int128) {
        let lead = stamp.instant - now
        return if lead > 0 || (lead == 0 && stamp.part > 0) { (stamp, lead) } else { (Stamp(instant: now), 0) }
    }

    /// Whether this limit admits `cost` at `now`: the debt and the cost together are within the window.
    @inlinable
    func admits(_ cost: Int, at now: Int128, given stamp: Stamp) -> Bool {
        guard Int128(cost) <= most else { return false }
        let (from, lead) = base(stamp, at: now)
        let slack = window - Int128(cost) * span - Int128(from.part)
        return slack >= 0 && lead <= whole(slack)
    }

    /// Consumes `cost`, which this limit admits at `now`, and says what remains and when the key is full again.
    @inlinable
    func take(_ cost: Int, at now: Int128, from stamp: inout Stamp) -> (remaining: Int, full: Int128) {
        let (from, lead) = base(stamp, at: now)
        let total = Int128(from.part) + Int128(cost) * span
        let (steps, part) = units == 1 ? (total, 0) : total.quotientAndRemainder(dividingBy: units)
        let next = Stamp(instant: from.instant + steps, part: Int64(part))
        if cost > 0 { stamp = next }
        return (count(window - lead * units - total), part > 0 ? next.instant + 1 : next.instant)
    }

    /// What remains at `now` and when the key is full again, with nothing consumed, and the first instant from
    /// `now` on that admits `cost`; nil when no instant does, the cost being above the burst.
    @inlinable
    func read(_ cost: Int, at now: Int128, given stamp: Stamp) -> (remaining: Int, full: Int128, retry: Int128?) {
        let (from, lead) = base(stamp, at: now)
        let room = window - Int128(from.part)
        let left = room >= 0 && lead <= whole(room) ? count(room - lead * units) : 0
        let full = from.part > 0 ? from.instant + 1 : from.instant
        guard Int128(cost) <= most else { return (left, full, nil) }
        let spare = room - Int128(cost) * span
        let back = units == 1 ? spare : spare % units < 0 ? spare / units - 1 : spare / units
        return (left, full, max(now, from.instant - back))
    }

    /// How many whole units fit in `room` grains, which are not negative and within the window.
    @inlinable
    func count(_ room: Int128) -> Int {
        guard let near = UInt64(exactly: room), let step = UInt64(exactly: span) else { return Int(room / span) }
        return Int(near / step)
    }
}

extension Rate.Limit {
    /// One decision for a key under every limit at once, with instants as attoseconds from the owner's origin.
    /// The key's stamps start at `offset`: the one it is held until, then one for each limit. It consumes from
    /// every limit or from none.
    @inlinable
    static func decide(_ cost: Int, at now: Int128, under limits: [Self], in stamps: inout [Stamp], from offset: Int) -> Reading {
        let held = stamps[offset].instant
        let admitted = held <= now && limits.indices.allSatisfy { limits[$0].admits(cost, at: now, given: stamps[offset + 1 + $0]) }
        var remaining = Int.max
        var full = now
        var retry: Int128? = max(held, now)
        limits.indices.forEach { index in
            if admitted {
                let after = limits[index].take(cost, at: now, from: &stamps[offset + 1 + index])
                remaining = min(remaining, after.remaining)
                full = max(full, after.full)
            } else {
                let seen = limits[index].read(cost, at: now, given: stamps[offset + 1 + index])
                remaining = min(remaining, seen.remaining)
                full = max(full, seen.full)
                retry = seen.retry.flatMap { later in retry.map { max($0, later) } }
            }
        }
        return Reading(admitted: admitted, changed: admitted && cost > 0, remaining: remaining, full: full, retry: retry)
    }

    /// Holds a key until `instant`, unless it is held longer already; its strikes are kept while they still
    /// count. It says whether it changed the stamp.
    @inlinable
    static func bar(until instant: Int128, at now: Int128, under backoff: Backoff?, in stamps: inout [Stamp], from offset: Int) -> Bool {
        guard instant > now, instant > stamps[offset].instant else { return false }
        stamps[offset] = Stamp(instant: instant, part: strikes(at: now, under: backoff, given: stamps[offset]))
        return true
    }

    /// The strikes that still count at `now`: none once the key has been free for the backoff's ceiling.
    @inlinable
    static func strikes(at now: Int128, under backoff: Backoff?, given stamp: Stamp) -> Int64 {
        guard let backoff, now < stamp.instant + backoff.ceiling.attoseconds else { return 0 }
        return stamp.part
    }

    /// One more strike: the key is held from `now` for the backoff's delay after that many, and no shorter than
    /// it was held already. It gives the instant the key is held until.
    @inlinable
    static func strike(at now: Int128, under backoff: Backoff, in stamps: inout [Stamp], from offset: Int) -> Int128 {
        let count = min(strikes(at: now, under: backoff, given: stamps[offset]), Int64.max - 1) + 1
        let until = max(stamps[offset].instant, now + backoff.delay(after: Cardinal(UInt(count))).attoseconds)
        stamps[offset] = Stamp(instant: until, part: count)
        return until
    }
}
