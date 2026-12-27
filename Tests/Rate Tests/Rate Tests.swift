import Rate
import Testing

enum `Rate Tests` {}

extension `Rate Tests` {
    @Suite
    struct `A rate lays ticks end to end from instant zero` {}
}

extension `Rate Tests`.`A rate lays ticks end to end from instant zero` {
    static func rates() throws -> [Rate] {
        try [(30000, 1001), (24000, 1001), (30, 1), (48000, 1), (1, 3), (7, 5)].map { pair in
            try Rate(Integer(pair.0), per: Integer(pair.1))
        }
    }

    @Test
    func `only a positive fraction is a rate`() throws {
        #expect(throws: Rate.Error.nonpositive) { try Rate(0) }
        #expect(throws: Rate.Error.nonpositive) { try Rate(-30) }
        #expect(throws: Rate.Error.nonpositive) { try Rate(30, per: -1) }
        #expect(throws: Rate.Error.units) { try Rate(30, per: 0) }
        #expect(try Rate(60, per: 2) == Rate(30))
        #expect(try Rate(-30, per: -1) == Rate(30))
        #expect(try Rate(30000, per: 1001).period == Rational(numerator: 1001, denominator: 30000))
    }

    @Test
    func `every tick starts where the one before ends and holds its own centre`() throws {
        for rate in try Self.rates() {
            #expect(rate.start(of: 0) == .zero)
            for index in (-40...40).map(Integer.init) {
                let (start, centre, end) = (rate.start(of: index), rate.centre(of: index), rate.start(of: index + 1))
                #expect(end - start == rate.period)
                #expect(centre - start == end - centre)
                #expect(rate.index(at: start) == index)
                #expect(rate.index(at: centre) == index)
                #expect(rate.index(at: end) == index + 1)
            }
        }
    }

    @Test
    func `a position in ticks and its instant are each other's inverse`() throws {
        for rate in try Self.rates() {
            for numerator in (-40...40) {
                let position = try Rational(numerator: Integer(numerator), denominator: 8)
                let instant = rate.instant(at: position)
                #expect(rate.position(at: instant) == position)
                #expect(rate.index(at: instant) == position.floor)
            }
            for index in (-10...10).map(Integer.init) {
                #expect(rate.instant(at: Rational(index)) == rate.start(of: index))
                #expect(rate.position(at: rate.centre(of: index)) * Rational(2) == Rational(2 * index + 1))
            }
        }
    }

    @Test
    func `ticks ended and ticks started differ only inside a tick`() throws {
        for rate in try Self.rates() {
            for index in (-40...40).map(Integer.init) {
                #expect(rate.started(before: rate.start(of: index)) == index)
                #expect(rate.started(before: rate.centre(of: index)) == index + 1)
                #expect(rate.index(at: rate.centre(of: index)) == index)
            }
        }
    }

    @Test
    func `the ticks of one rate inside the ticks of another add up without drift`() throws {
        let frames = try Rate(30000, per: 1001)
        let samples = try Rate(48000)
        var total = Integer.zero
        var counts: Set<Integer> = []
        for frame in (0..<3003).map(Integer.init) {
            let count = samples.started(before: frames.start(of: frame + 1)) - samples.started(before: frames.start(of: frame))
            counts.insert(count)
            total += count
        }
        #expect(total == 4_809_605)
        #expect(counts == [1601, 1602])
        #expect(samples.index(at: frames.start(of: 3003)) == 4_809_604)
    }

    @Test
    func `a tick's elapsed time is its exact start cut to whole nanoseconds`() throws {
        let fractional = try Rate(30000, per: 1001)
        #expect(fractional.elapsed(at: 1) == .nanoseconds(33_366_666))
        #expect(fractional.elapsed(at: 30000) == .seconds(1001))
        #expect(try Rate(30).elapsed(at: Integer(Int.max)) == nil)
    }

    @Test
    func `the nearest tick is the one whose start is nearest the instant`() throws {
        let rate = try Rate(48_000)
        #expect(rate.nearest(to: 1.0) == 48_000)
        #expect(rate.nearest(to: 1.49 / 48_000) == 1)
        #expect(rate.nearest(to: -1.6 / 48_000) == -2)
        let half = try Rational(numerator: 1, denominator: 96_000)
        #expect(rate.nearest(to: half) == 1)
        #expect(rate.nearest(to: Rational.zero - half) == 0)
    }

    @Test
    func `an instant that is no number, or infinite, has no nearest tick`() throws {
        let rate = try Rate(48_000)
        for instant in [Double.nan, .infinity, -.infinity] { #expect(rate.nearest(to: instant) == nil) }
    }

    @Test
    func `an instant whose tick is past the largest machine integer has its exact nearest tick`() throws {
        let rate = try Rate(1, per: 2)
        for instant in [0x1p200, -0x1p200, Double.greatestFiniteMagnitude] {
            #expect(rate.nearest(to: instant) == (try Rational(exactly: instant) * .half).numerator)
        }
        let fast = try Rate(Rational(exactly: Double.greatestFiniteMagnitude) * 4)
        #expect(fast.nearest(to: 0.0) == 0)
        #expect(fast.nearest(to: 0.25) == (try Rational(exactly: Double.greatestFiniteMagnitude)).numerator)
    }

    @Test
    func `a tick cannot be cut into zero parts`() throws {
        let rate = try Rate(30)
        #expect(throws: Rational.Error.denominator) { try rate.instant(1, over: 0) }
    }

    @Test
    func `a count of ticks, or of their parts, has its exact instant`() throws {
        let rate = try Rate(30)
        #expect(rate.instant(45) == (try Rational(numerator: 3, denominator: 2)))
        #expect(try rate.instant(1, over: 4) == (try Rational(numerator: 1, denominator: 120)))
        #expect(rate.instant(-30) == Rational.zero - 1)
    }
}
