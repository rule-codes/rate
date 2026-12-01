public import Rational

/// A steady beat: so many ticks in each unit of time, as an exact positive fraction.
///
/// Tick `index` lasts from `start(of: index)` up to, but not at, `start(of: index + 1)`.
/// Tick zero starts at instant zero, and ticks run both ways from there.
public struct Rate: Hashable, Sendable {
    /// Ticks in one unit of time: 30000/1001 for the NTSC frame rate in seconds.
    public let frequency: Rational

    /// Fails with `.nonpositive` for zero or a negative fraction.
    public init(_ frequency: Rational) throws(Error) {
        guard frequency.polarity == .positive else { throw .nonpositive }
        self.frequency = frequency
    }

    /// `count` ticks in every `units` units of time. Fails with `.units` for no units and
    /// with `.nonpositive` when the fraction is zero or negative.
    public init(_ count: Integer, per units: Integer = 1) throws(Error) {
        let fraction: Rational
        do throws(Rational.Error) {
            fraction = try Rational(numerator: count, denominator: units)
        } catch {
            throw .units
        }
        try self.init(fraction)
    }
}

extension Rate {
    /// How long one tick lasts: 1001/30000 of a second at 30000/1001 a second.
    public var period: Rational {
        do throws(Rational.Error) {
            return try frequency.inverted()
        } catch {
            preconditionFailure("a rate is positive")
        }
    }

    /// The instant tick `index` starts.
    public func start(of index: Integer) -> Rational { Rational(index) * period }

    /// The instant halfway through tick `index`.
    public func centre(of index: Integer) -> Rational { Rational(2 * index + 1) * period * Self.half }

    /// The instant `position` ticks after instant zero, for any fraction of a tick: `start(of:)` for a
    /// whole number, `centre(of:)` for a whole number and a half.
    public func instant(at position: Rational) -> Rational { position * period }

    /// How many ticks `instant` is after instant zero, as an exact fraction: the inverse of `instant(at:)`.
    public func position(at instant: Rational) -> Rational { instant * frequency }

    /// The tick that is running at `instant`. It is also the number of ticks that ended at or before a
    /// non-negative `instant`.
    public func index(at instant: Rational) -> Integer { (instant * frequency).floor }

    /// The number of ticks that start before `instant`, counted from tick zero; negative before instant zero.
    public func started(before instant: Rational) -> Integer { (instant * frequency).ceiling }
}

extension Rate {
    static var half: Rational {
        do throws(Rational.Error) {
            return try Rational(numerator: 1, denominator: 2)
        } catch {
            preconditionFailure("two is not zero")
        }
    }
}

extension Rate {
    /// How long after instant zero tick `index` starts, for ticks counted in seconds: the exact start, cut to whole
    /// nanoseconds, so no error builds up from tick to tick; nil for one past what 64 bits of nanoseconds count.
    public func elapsed(at index: Integer) -> Duration? {
        (start(of: index) * Rational(1_000_000_000 as Integer)).floor.exactly(Int64.self).map(Duration.nanoseconds)
    }
}

extension Rate {
    /// The tick whose start is nearest `instant`, the later of two as near.
    public func nearest(to instant: Rational) -> Integer { (instant * frequency + Self.half).floor }

    /// The tick whose start is nearest `instant`, given and worked out in floating point, the one farther from tick
    /// zero of two as near. It traps where no `Int` counts that far, or for an instant that is not finite.
    public func nearest(to instant: Double) -> Integer {
        Integer(Int((instant * frequency.approximation(as: Double.self)).rounded()))
    }
}

extension Rate {
    /// The instant `count` ticks after tick zero's start, or that many of the equal parts a tick is cut into. It
    /// traps for no parts.
    public func instant(_ count: Integer, over parts: Integer = 1) -> Rational {
        do throws(Rational.Error) {
            return instant(at: try Rational(numerator: count, denominator: parts))
        } catch {
            preconditionFailure("a tick is cut into at least one part")
        }
    }
}

/// The frame rates video is made at, in frames per second.
extension Rate {
    /// 24000/1001, film carried in NTSC video.
    public static let film = Self.frames(24000, per: 1001)
    /// 30000/1001, NTSC video.
    public static let ntsc = Self.frames(30000, per: 1001)
    /// 30 exactly.
    public static let thirty = Self.frames(30, per: 1)

    private static func frames(_ count: Integer, per seconds: Integer) -> Self {
        do throws(Rate.Error) {
            return try Self(count, per: seconds)
        } catch {
            preconditionFailure("a positive count over positive seconds is a rate")
        }
    }
}
