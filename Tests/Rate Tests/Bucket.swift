import Rate

/// The limit as its law states it, in exact fractions and with no thought for speed: a debt in units that is
/// paid off at the rate, and an attempt admitted while the debt and its cost stay within the burst. Instants
/// must not go back.
struct Bucket {
    /// Units an attosecond.
    let rate: Rational
    let burst: Rational
    var debt = Rational.zero
    var last = Rational.zero

    init(_ limit: Rate.Limit) throws(Rational.Error) {
        self.rate = limit.rate.frequency * (try Rational(numerator: 1 as Integer, denominator: 1_000_000_000_000_000_000 as Integer))
        self.burst = Rational(Int(clamping: limit.burst))
    }
}

extension Bucket {
    func owed(at instant: Moment) -> Rational {
        let paid = rate * (instant.exact - last)
        return debt > paid ? debt - paid : .zero
    }

    func admits(_ cost: Int, at instant: Moment) -> Bool { owed(at: instant) + Rational(cost) <= burst }

    func remaining(at instant: Moment) -> Integer { (burst - owed(at: instant)).floor }

    mutating func consume(_ cost: Int, at instant: Moment) {
        debt = owed(at: instant) + Rational(cost)
        last = instant.exact
    }
}
