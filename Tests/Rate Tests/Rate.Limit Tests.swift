import Rate
import Testing

extension `Rate Tests` {
    @Suite
    struct `A limit admits a rate and a burst, exactly` {}
}

extension `Rate Tests`.`A limit admits a rate and a burst, exactly` {
    /// Limits whose units come a whole number of attoseconds apart, and limits whose units do not. The last
    /// gives back more than its burst every attosecond.
    static func limits() throws -> [Rate.Limit] {
        try [
            Rate.Limit(5, per: .seconds(60)),
            Rate.Limit(100, per: .seconds(3600), burst: 20),
            Rate.Limit(3, per: .seconds(1), burst: 2),
            Rate.Limit(7, per: .seconds(5), burst: 1),
            Rate.Limit(30000, per: .seconds(1001), burst: 7),
            Rate.Limit(1_000_000_007, per: .seconds(1), burst: 3),
            Rate.Limit(1000, per: Duration(attoseconds: 7), burst: 4),
        ]
    }

    @Test
    func `only positive terms that fit make a limit, and equal fractions are equal limits`() throws {
        #expect(throws: Rate.Limit.Error.nonpositive) { try Rate.Limit(0, per: .seconds(1)) }
        #expect(throws: Rate.Limit.Error.nonpositive) { try Rate.Limit(1, per: .zero) }
        #expect(throws: Rate.Limit.Error.nonpositive) { try Rate.Limit(1, per: .seconds(-1)) }
        #expect(throws: Rate.Limit.Error.nonpositive) { try Rate.Limit(1, per: .seconds(1), burst: 0) }
        #expect(throws: Rate.Limit.Error.overflow) { try Rate.Limit(1, per: .seconds(1_000_000_000_000), burst: .max) }
        #expect(throws: Rate.Limit.Error.overflow) { try Rate.Limit(.max, per: .seconds(1)) }
        #expect(try Rate.Limit(60, per: .seconds(2), burst: 5) == Rate.Limit(30, per: .seconds(1), burst: 5))
        #expect(try Rate.Limit(60, per: .seconds(2), burst: 5) != Rate.Limit(30, per: .seconds(1), burst: 6))
        #expect(try Rate.Limit(5, per: .seconds(60)).burst == 5)
        #expect(try Rate.Limit(30000, per: .seconds(1001), burst: 2).rate == Rate.ntsc)
        #expect(try Rate.Limit(5, per: .seconds(60)).recovery == .seconds(60))
        #expect(try Rate.Limit(3, per: .seconds(1), burst: 1).recovery == Duration(attoseconds: 333_333_333_333_333_334))
    }

    @Test(arguments: try limits(), [UInt64](0..<6))
    func `a limit decides as its law does, and says to the attosecond what remains, when it is full and when to retry`(
        limit: Rate.Limit,
        seed: UInt64
    ) throws {
        var dice = Dice(seed: seed)
        var bucket = try Bucket(limit)
        var state = Rate.Limit.State<Moment>([limit])
        for (instant, cost) in dice.arrivals(250, under: limit) {
            let lawful = bucket.admits(cost, at: instant)
            let decision = state.attempt(Cardinal(UInt(cost)), at: instant)
            if lawful { bucket.consume(cost, at: instant) }
            #expect(decision.admitted == lawful)
            #expect(Integer(Int(clamping: decision.remaining)) == bucket.remaining(at: instant))
            #expect(bucket.owed(at: decision.full) == .zero)
            #expect(decision.full == instant || bucket.owed(at: decision.full.before) > .zero)
            switch decision.verdict {
            case .admitted:
                break

            case .refused(let retry):
                #expect(retry > instant)
                #expect(bucket.admits(cost, at: retry))
                #expect(!bucket.admits(cost, at: retry.before))

            case .impossible:
                #expect(Cardinal(UInt(cost)) > limit.burst)
            }
        }
    }

    @Test(arguments: try limits(), [UInt64](0..<6))
    func `over any stretch of time a key is admitted at most the rate times its length, and the burst`(
        limit: Rate.Limit,
        seed: UInt64
    ) throws {
        var dice = Dice(seed: seed)
        var state = Rate.Limit.State<Moment>([limit])
        let rate = try Bucket(limit).rate
        let burst = Rational(Int(clamping: limit.burst))
        let admitted = dice.arrivals(250, under: limit).filter { state.attempt(Cardinal(UInt($0.cost)), at: $0.instant).admitted }
        #expect(admitted.count > 25)
        var total = 0
        var least: Rational?
        let excesses = admitted.filter { arrival in
            let paid = rate * arrival.instant.exact
            let before = Rational(total) - paid
            let floor = least.map { min($0, before) } ?? before
            least = floor
            total += arrival.cost
            return Rational(total) - paid - floor > burst
        }
        #expect(excesses.isEmpty)
    }

    @Test(arguments: try limits().dropLast())
    func `a key that takes each unit as soon as it may gets the whole bound, so the limit is no stricter than its law`(
        limit: Rate.Limit
    ) throws {
        var state = Rate.Limit.State<Moment>([limit])
        let rate = try Bucket(limit).rate
        let start = Moment(12_345)
        var now = start
        var total = Integer.zero
        var waited = false
        for _ in 0..<200 {
            switch state.attempt(at: now).verdict {
            case .admitted:
                total += 1
                let earned: Integer = (rate * (now.exact - start.exact)).floor
                #expect(total <= earned + Integer(Int(clamping: limit.burst)))
                #expect(!waited || total == earned + Integer(Int(clamping: limit.burst)))

            case .refused(let retry):
                waited = true
                now = retry

            case .impossible:
                Issue.record("one unit is never above a burst")
            }
        }
        #expect(total > 90)
    }

    @Test(arguments: try limits())
    func `a key that was idle has its full burst back at the instant the decision named, and not before`(limit: Rate.Limit) {
        var state = Rate.Limit.State<Moment>([limit])
        let spent = state.attempt(limit.burst, at: Moment(0))
        #expect(spent.admitted)
        #expect(spent.remaining == 0)
        #expect(spent.full == Moment(limit.recovery.attoseconds))
        var early = state
        #expect(early.attempt(limit.burst, at: spent.full.before).verdict == .refused(retry: spent.full))
        #expect(state.attempt(0, at: spent.full).remaining == limit.burst)
        #expect(state.attempt(limit.burst, at: spent.full).admitted)
    }

    @Test
    func `a refusal consumes nothing, a cost of nothing only reads, and a cost above the burst is never admitted`() throws {
        let limit = try Rate.Limit(5, per: .seconds(60))
        var state = Rate.Limit.State<Moment>([limit])
        #expect(state.attempt(3, at: Moment(0)).remaining == 2)
        #expect(state.attempt(3, at: Moment(0)).verdict == .refused(retry: Moment(Duration.seconds(12).attoseconds)))
        #expect(state.attempt(3, at: Moment(0)).remaining == 2)
        #expect(state.attempt(0, at: Moment(0)) == state.attempt(0, at: Moment(0)))
        #expect(state.attempt(0, at: Moment(0)).admitted)
        #expect(state.attempt(6, at: Moment(0)).verdict == .impossible)
        #expect(state.attempt(2, at: Moment(0)).remaining == 0)
        #expect(state.attempt(2, at: Moment(0)).full == Moment(Duration.seconds(60).attoseconds))
        #expect(Rate.Limit.State<Moment>([]).limits.isEmpty)
        var free = Rate.Limit.State<Moment>([])
        let unbounded = free.attempt(.max, at: Moment(0))
        #expect(unbounded.admitted)
        #expect(unbounded.remaining == .max)
        #expect(unbounded.full == Moment(0))
    }
}
