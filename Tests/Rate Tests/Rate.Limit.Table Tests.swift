import Rate
import Testing

extension `Rate Tests` {
    @Suite
    struct `A table keeps many keys and forgets the idle ones` {}
}

extension `Rate Tests`.`A table keeps many keys and forgets the idle ones` {
    static func limits() throws -> [Rate.Limit] {
        try [Rate.Limit(5, per: .seconds(60)), Rate.Limit(100, per: .seconds(3600), burst: 20)]
    }

    @Test(arguments: [UInt64](0..<16))
    func `forgetting idle keys changes no decision`(seed: UInt64) throws {
        let limits = try Self.limits()
        let backoff = try Rate.Limit.Backoff(first: .seconds(1), ceiling: .seconds(60))
        let horizon = Duration.seconds(720).attoseconds
        var dice = Dice(seed: seed)
        var table = Rate.Limit.Table<Int, Moment>(limits, backoff: backoff)
        var kept: [Int: Rate.Limit.State<Moment>] = [:]
        var now = Int128(0)
        var peak = 0
        var step = 0
        for _ in 0..<4000 {
            step += 1
            switch Int.random(in: 0..<40, using: &dice) {
            case 0: now += horizon * Int128(Int.random(in: 1...3, using: &dice))
            case 1...4: now += Int128.random(in: 0...horizon / 4, using: &dice)
            case 5...9: break
            default: now += Int128.random(in: 0...Duration.seconds(20).attoseconds, using: &dice)
            }
            let recent = step / 40
            let key = Bool.random(using: &dice) ? recent + Int.random(in: 0..<4, using: &dice) : Int.random(in: 0...recent, using: &dice)
            let instant = Moment(now)
            var state = kept[key] ?? Rate.Limit.State(limits, backoff: backoff)
            switch Int.random(in: 0..<25, using: &dice) {
            case 0, 1:
                #expect(table.penalise(key, at: instant) == state.penalise(at: instant))

            case 2:
                table.forgive(key)
                state.forgive()

            case 3, 4:
                let until = Moment(now + Int128.random(in: 0...horizon * 2, using: &dice))
                table.hold(key, until: until, at: instant)
                state.hold(until: until, at: instant)

            default:
                let cost = Cardinal(UInt(Int.random(in: 0...6, using: &dice)))
                #expect(table.attempt(cost, for: key, at: instant) == state.attempt(cost, at: instant))
            }
            kept[key] = state
            peak = max(peak, table.count)
        }
        #expect(peak < kept.count)
        #expect(table.count <= kept.count)
        now += horizon * 4
        #expect(table.attempt(0, for: 0, at: Moment(now)).remaining == 5)
        now += horizon
        #expect(table.attempt(0, for: 0, at: Moment(now)).remaining == 5)
        #expect(table.count == 0)
    }

    @Test
    func `a table holds only the keys of its last two spans, however many it has seen`() throws {
        var table = Rate.Limit.Table<Int, Moment>(try Self.limits())
        let step = Duration.milliseconds(720).attoseconds
        var peak = 0
        for key in Array(0..<100_000) {
            #expect(table.attempt(for: key, at: Moment(Int128(key) * step)).remaining == 4)
            peak = max(peak, table.count)
        }
        #expect(peak <= 2002)
        #expect(peak >= 1000)
    }

    @Test
    func `a key that was only read or refused is not kept`() throws {
        var table = Rate.Limit.Table<String, Moment>(try Self.limits())
        #expect(table.attempt(0, for: "read", at: Moment(0)).admitted)
        #expect(table.attempt(6, for: "refused", at: Moment(0)).verdict == .impossible)
        table.forgive("unknown")
        table.hold("past", until: Moment(0), at: Moment(1))
        #expect(table.count == 0)
        #expect(table.attempt(for: "kept", at: Moment(1)).admitted)
        #expect(table.count == 1)
    }

    @Test
    func `a table never goes back in time`() throws {
        var table = Rate.Limit.Table<String, Moment>(try Self.limits())
        let late = Moment(Duration.seconds(100).attoseconds)
        #expect(table.attempt(5, for: "key", at: late).admitted)
        let again = table.attempt(for: "key", at: Moment(0))
        #expect(again.verdict == .refused(retry: late.advanced(by: .seconds(12))))
        #expect(again == table.attempt(for: "key", at: late))
    }
}
