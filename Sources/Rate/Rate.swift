public import Rational

public struct Rate: Hashable, Sendable {
    public let frequency: Rational
    public let period: Rational

    public init(_ frequency: Rational) throws(Error) {
        let period: Rational
        do throws(Rational.Error) { period = try frequency.inverted() } catch { throw .nonpositive }
        guard period.polarity == .positive else { throw .nonpositive }
        self.frequency = frequency
        self.period = period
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
    public func start(of index: Integer) -> Rational { Rational(index) * period }

    public func centre(of index: Integer) -> Rational { Rational(2 * index + 1) * period * .half }

    public func instant(at position: Rational) -> Rational { position * period }

    public func position(at instant: Rational) -> Rational { instant * frequency }

    public func index(at instant: Rational) -> Integer { (instant * frequency).floor }

    public func started(before instant: Rational) -> Integer { (instant * frequency).ceiling }
}

extension Rate {
    public func elapsed(at index: Integer) -> Duration? {
        (start(of: index) * Rational(1_000_000_000 as Integer)).floor.exactly(Int64.self).map(Duration.nanoseconds)
    }
}

extension Rate {
    public func nearest(to instant: Rational) -> Integer { (instant * frequency + .half).floor }

    public func nearest(to instant: Double) -> Integer? {
        if let index = Int(exactly: (instant * frequency.approximation(as: Double.self)).rounded()) { return Integer(index) }
        do throws(Rational.Error) { return nearest(to: try Rational(exactly: instant)) } catch { return nil }
    }
}

extension Rate {
    public func instant(_ count: Integer) -> Rational { start(of: count) }

    public func instant(_ count: Integer, over parts: Integer) throws(Rational.Error) -> Rational {
        instant(at: try Rational(numerator: count, denominator: parts))
    }
}
