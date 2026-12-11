public import Cardinal
import Rational

extension Rate {
    public struct Limit: Hashable, Sendable {
        @usableFromInline
        let units: Int128

        @usableFromInline
        let span: Int128

        @usableFromInline
        let most: Int128

        @usableFromInline
        let window: Int128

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
    public var burst: Cardinal { Cardinal(UInt(most)) }

    public var rate: Rate {
        do throws(Rate.Error) {
            return try Rate(Integer(units) * 1_000_000_000_000_000_000, per: Integer(span))
        } catch {
            preconditionFailure("a limit's rate is positive")
        }
    }

    public var recovery: Duration { Duration(attoseconds: (window + units - 1) / units) }
}

extension Rate.Limit {
    static func divisor(_ first: Int128, _ second: Int128) -> Int128 {
        var (larger, smaller) = (first, second)
        while smaller != 0 { (larger, smaller) = (smaller, larger % smaller) }
        return larger
    }

    @inlinable
    func whole(_ value: Int128) -> Int128 { units == 1 ? value : value / units }

    @inlinable
    func base(_ stamp: Stamp, at now: Int128) -> (stamp: Stamp, lead: Int128) {
        let lead = stamp.instant - now
        return if lead > 0 || (lead == 0 && stamp.part > 0) { (stamp, lead) } else { (Stamp(instant: now), 0) }
    }

    @inlinable
    func admits(_ cost: Int, at now: Int128, given stamp: Stamp) -> Bool {
        guard Int128(cost) <= most else { return false }
        let (from, lead) = base(stamp, at: now)
        let slack = window - Int128(cost) * span - Int128(from.part)
        return slack >= 0 && lead <= whole(slack)
    }

    @inlinable
    func take(_ cost: Int, at now: Int128, from stamp: inout Stamp) -> (remaining: Int, full: Int128) {
        let (from, lead) = base(stamp, at: now)
        let total = Int128(from.part) + Int128(cost) * span
        let (steps, part) = units == 1 ? (total, 0) : total.quotientAndRemainder(dividingBy: units)
        let next = Stamp(instant: from.instant + steps, part: Int64(part))
        if cost > 0 { stamp = next }
        return (count(window - lead * units - total), part > 0 ? next.instant + 1 : next.instant)
    }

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

    @inlinable
    func count(_ room: Int128) -> Int {
        guard let near = UInt64(exactly: room), let step = UInt64(exactly: span) else { return Int(room / span) }
        return Int(near / step)
    }
}

extension Rate.Limit {
    @inlinable
    static func decide(_ cost: Int, at now: Int128, under limits: [Self], in stamps: inout [Stamp], from offset: Int) -> Reading {
        let held = stamps[offset].instant
        let admitted = held <= now && limits.indices.allSatisfy { limits[$0].admits(cost, at: now, given: stamps[offset + 1 + $0]) }
        var remaining = Int.max
        var full = now
        var retry: Int128? = max(held, now)
        for index in limits.indices {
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

    @inlinable
    static func bar(until instant: Int128, at now: Int128, under backoff: Backoff?, in stamps: inout [Stamp], from offset: Int) -> Bool {
        guard instant > now, instant > stamps[offset].instant else { return false }
        stamps[offset] = Stamp(instant: instant, part: strikes(at: now, under: backoff, given: stamps[offset]))
        return true
    }

    @inlinable
    static func strikes(at now: Int128, under backoff: Backoff?, given stamp: Stamp) -> Int64 {
        guard let backoff, now < stamp.instant + backoff.ceiling.attoseconds else { return 0 }
        return stamp.part
    }

    @inlinable
    static func strike(at now: Int128, under backoff: Backoff, in stamps: inout [Stamp], from offset: Int) -> Int128 {
        let count = min(strikes(at: now, under: backoff, given: stamps[offset]), Int64.max - 1) + 1
        let until = max(stamps[offset].instant, now + backoff.delay(after: Cardinal(UInt(count))).attoseconds)
        stamps[offset] = Stamp(instant: until, part: count)
        return until
    }
}
