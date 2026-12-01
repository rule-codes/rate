import Rate
import Testing

extension `Rate Tests` {
    @Suite
    struct `A key under several limits, holds and strikes` {}
}

extension `Rate Tests`.`A key under several limits, holds and strikes` {
    static func second(_ count: Int64) -> Moment { Moment(Duration.seconds(count).attoseconds) }

    @Test(arguments: [UInt64](0..<12))
    func `several limits admit only when every one admits, and then consume from all or from none`(seed: UInt64) throws {
        let limits = try [
            Rate.Limit(5, per: .seconds(60)),
            Rate.Limit(12, per: .seconds(600), burst: 9),
            Rate.Limit(3, per: .seconds(7), burst: 4),
        ]
        var dice = Dice(seed: seed)
        var joint = Rate.Limit.State<Moment>(limits)
        var alone = limits.map { Rate.Limit.State<Moment>([$0]) }
        var blockers: Set<Int> = []
        for (instant, cost) in dice.arrivals(300, under: limits[Int(seed) % 3]) {
            let units = Cardinal(UInt(cost))
            let trials = alone.map { state in
                var copy = state
                return copy.attempt(units, at: instant)
            }
            let lawful = trials.allSatisfy { $0.admitted }
            let decision = joint.attempt(units, at: instant)
            #expect(decision.admitted == lawful)
            let settled = alone.indices.map { alone[$0].attempt(lawful ? units : 0, at: instant) }
            #expect(decision.remaining == settled.map { $0.remaining }.min())
            #expect(decision.full == settled.map { $0.full }.max())
            guard !lawful else { continue }
            blockers.formUnion(trials.indices.filter { !trials[$0].admitted })
            let retries = trials.map { trial in
                switch trial.verdict {
                case .admitted: Optional(instant)
                case .refused(let retry): Optional(retry)
                case .impossible: Optional<Moment>.none
                }
            }
            let expected: Rate.Limit.Verdict<Moment> =
                retries.contains(nil) ? .impossible : .refused(retry: retries.compactMap { $0 }.max() ?? instant)
            #expect(decision.verdict == expected)
        }
        #expect(!blockers.isEmpty)
    }

    @Test
    func `five a minute and eight an hour: the hour refuses what the minute would admit, and the minute keeps its unit`() throws {
        let minute = try Rate.Limit(5, per: .seconds(60))
        let hour = try Rate.Limit(8, per: .seconds(3600))
        var both = Rate.Limit.State<Moment>([minute, hour])
        var single = Rate.Limit.State<Moment>([minute])
        #expect(both.attempt(5, at: Self.second(0)).admitted)
        #expect(single.attempt(5, at: Self.second(0)).admitted)
        #expect(both.attempt(at: Self.second(0)).verdict == .refused(retry: Self.second(12)))
        for step in [12, 24, 36] as [Int64] {
            #expect(both.attempt(at: Self.second(step)).admitted)
            #expect(single.attempt(at: Self.second(step)).admitted)
        }
        let refused = both.attempt(at: Self.second(48))
        #expect(refused.verdict == .refused(retry: Self.second(450)))
        #expect(refused.remaining == 0)
        #expect(refused.full == Self.second(3600))
        var minuteOnly = both
        #expect(single.attempt(0, at: Self.second(48)).remaining == 1)
        #expect(both.attempt(at: Self.second(450)).admitted)
        #expect(minuteOnly.attempt(2, at: Self.second(48)).verdict == .refused(retry: Self.second(900)))
    }

    @Test
    func `a hold refuses until its instant, consumes nothing, and never shortens a longer one`() throws {
        var state = Rate.Limit.State<Moment>([try Rate.Limit(2, per: .seconds(10))])
        state.hold(until: Self.second(30), at: Self.second(0))
        state.hold(until: Self.second(20), at: Self.second(1))
        state.hold(until: Self.second(1), at: Self.second(5))
        let held = state.attempt(at: Self.second(10))
        #expect(held.verdict == .refused(retry: Self.second(30)))
        #expect(held.remaining == 2)
        #expect(state.attempt(at: Self.second(30).before).verdict == .refused(retry: Self.second(30)))
        #expect(state.attempt(3, at: Self.second(10)).verdict == .impossible)
        #expect(state.attempt(2, at: Self.second(30)).admitted)
        state.hold(until: Self.second(31), at: Self.second(30))
        #expect(state.attempt(2, at: Self.second(30)).verdict == .refused(retry: Self.second(40)))
        #expect(state.attempt(0, at: Self.second(30)).verdict == .refused(retry: Self.second(31)))
    }

    @Test
    func `each strike in a row holds a key twice as long, up to the ceiling, until it is forgiven or stays free`() throws {
        let backoff = try Rate.Limit.Backoff(first: .seconds(1), ceiling: .seconds(8))
        var state = Rate.Limit.State<Moment>([], backoff: backoff)
        #expect(state.penalise(at: Self.second(0)) == Self.second(1))
        #expect(!state.attempt(at: Self.second(0)).admitted)
        #expect(state.penalise(at: Self.second(1)) == Self.second(3))
        #expect(state.penalise(at: Self.second(3)) == Self.second(7))
        #expect(state.penalise(at: Self.second(7)) == Self.second(15))
        #expect(state.penalise(at: Self.second(15)) == Self.second(23))
        #expect(state.penalise(at: Self.second(16)) == Self.second(24))
        #expect(state.attempt(at: Self.second(24).before).verdict == .refused(retry: Self.second(24)))
        #expect(state.attempt(at: Self.second(24)).admitted)
        var free = state
        #expect(state.penalise(at: Self.second(32).before) == Self.second(40).before)
        #expect(free.penalise(at: Self.second(32)) == Self.second(33))
        state.forgive()
        #expect(state.attempt(at: Self.second(33)).verdict == .refused(retry: Self.second(40).before))
        #expect(state.penalise(at: Self.second(40)) == Self.second(41))
    }

    @Test
    func `a backoff doubles from its first delay and stops at its ceiling`() throws {
        #expect(throws: Rate.Limit.Error.nonpositive) { try Rate.Limit.Backoff(first: .zero, ceiling: .seconds(1)) }
        #expect(throws: Rate.Limit.Error.inverted) { try Rate.Limit.Backoff(first: .seconds(2), ceiling: .seconds(1)) }
        let backoff = try Rate.Limit.Backoff(first: .milliseconds(250), ceiling: .seconds(60))
        #expect(backoff.delay(after: 0) == .zero)
        #expect(backoff.delay(after: 1) == .milliseconds(250))
        #expect(backoff.delay(after: 4) == .seconds(2))
        #expect(backoff.delay(after: 8) == .seconds(32))
        #expect(backoff.delay(after: 9) == .seconds(60))
        #expect(backoff.delay(after: 200) == .seconds(60))
        #expect(backoff.delay(after: .max) == .seconds(60))
    }
}
