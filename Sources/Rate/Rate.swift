public import Rational

public struct Rate: Hashable, Sendable {
    public let frequency: Rational

    public init(_ frequency: Rational) throws(Error) {
        guard frequency.polarity == .positive else { throw .nonpositive }
        self.frequency = frequency
    }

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
    public var period: Rational {
        do throws(Rational.Error) {
            return try frequency.inverted()
        } catch {
            preconditionFailure("a rate is positive")
        }
    }

    public func start(of index: Integer) -> Rational { Rational(index) * period }

    public func centre(of index: Integer) -> Rational { Rational(2 * index + 1) * period * Self.half }

    public func instant(at position: Rational) -> Rational { position * period }

    public func position(at instant: Rational) -> Rational { instant * frequency }

    public func index(at instant: Rational) -> Integer { (instant * frequency).floor }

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
    public func elapsed(at index: Integer) -> Duration? {
        (start(of: index) * Rational(1_000_000_000 as Integer)).floor.exactly(Int64.self).map(Duration.nanoseconds)
    }
}

extension Rate {
    public func nearest(to instant: Rational) -> Integer { (instant * frequency + Self.half).floor }

    public func nearest(to instant: Double) -> Integer {
        Integer(Int((instant * frequency.approximation(as: Double.self)).rounded()))
    }
}

extension Rate {
    public func instant(_ count: Integer, over parts: Integer = 1) -> Rational {
        do throws(Rational.Error) {
            return instant(at: try Rational(numerator: count, denominator: parts))
        } catch {
            preconditionFailure("a tick is cut into at least one part")
        }
    }
}

extension Rate {
    public static let film = Self.frames(24000, per: 1001)
    public static let ntsc = Self.frames(30000, per: 1001)
    public static let thirty = Self.frames(30, per: 1)

    private static func frames(_ count: Integer, per seconds: Integer) -> Self {
        do throws(Rate.Error) {
            return try Self(count, per: seconds)
        } catch {
            preconditionFailure("a positive count over positive seconds is a rate")
        }
    }
}
