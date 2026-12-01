import Rate
import Testing

extension `Rate Tests` {
    @Suite(.serialized)
    struct Performance {}
}

extension `Rate Tests`.Performance {
    static let keys = 1_000_000

    /// Fewer in a build that is not optimised, which measures nothing worth reading.
    static var decisions: Int {
        #if DEBUG
            200_000
        #else
            8_000_000
        #endif
    }

    static func limits() throws -> [Rate.Limit] {
        try [Rate.Limit(5, per: .seconds(60)), Rate.Limit(100, per: .seconds(3600))]
    }

    static func report(_ name: String, _ count: Int, in elapsed: Duration) {
        let seconds = Double(elapsed.attoseconds) / 1e18
        let rate = (Double(count) / seconds).rounded()
        let each = (seconds / Double(count) * 1e9).rounded()
        print("benchmark: \(name): \(count) decisions in \(seconds) s: \(Int(rate)) decisions a second, \(Int(each)) ns each")
    }

    @Test(arguments: [1, 2])
    func `decisions a second by a table that holds a million keys`(limits: Int) throws {
        var table = Rate.Limit.Table<UInt64, Moment>(Array(try Self.limits().prefix(limits)))
        var dice = Dice(seed: 1)
        for key in Array(0..<UInt64(Self.keys)) { _ = table.attempt(for: key, at: Moment(0)) }
        #expect(table.count == Self.keys)
        let picks = (0..<Self.decisions).map { _ in UInt64.random(in: 0..<UInt64(Self.keys), using: &dice) }
        var admitted = 0
        let step = Duration.seconds(60).attoseconds / Int128(Self.decisions)
        let elapsed = ContinuousClock().measure {
            for (order, key) in picks.enumerated() where table.attempt(for: key, at: Moment(Int128(order) * step)).admitted {
                admitted += 1
            }
        }
        #expect(table.count == Self.keys)
        #expect(admitted > Self.decisions / 2)
        Self.report("table, \(limits) limit(s), \(Self.keys) keys, steady", Self.decisions, in: elapsed)
    }

    @Test
    func `decisions a second by a table whose every key is new, with a million kept and the idle forgotten`() throws {
        var table = Rate.Limit.Table<UInt64, Moment>([try Rate.Limit(5, per: .seconds(60))])
        let step = Duration.seconds(60).attoseconds / Int128(Self.keys)
        var peak = 0
        let elapsed = ContinuousClock().measure {
            for key in Array(0..<UInt64(Self.decisions)) {
                _ = table.attempt(for: key, at: Moment(Int128(key) * step))
                peak = max(peak, table.count)
            }
        }
        #expect(peak <= 2 * Self.keys + 2)
        Self.report("table, 1 limit, every key new, at most \(peak) kept", Self.decisions, in: elapsed)
    }

    @Test(arguments: [1, 8])
    func `decisions a second by a limiter that holds a million keys, through its lock and a real clock`(tasks: Int) async throws {
        let limiter = Rate.Limiter<UInt64, ContinuousClock>(try Self.limits(), clock: ContinuousClock())
        for key in Array(0..<UInt64(Self.keys)) { _ = limiter.attempt(for: key) }
        #expect(limiter.count == Self.keys)
        let share = Self.decisions / tasks
        let elapsed = await ContinuousClock().measure {
            await withTaskGroup(of: Void.self) { group in
                for task in Array(0..<tasks) {
                    group.addTask {
                        var dice = Dice(seed: UInt64(task))
                        for _ in 0..<share { _ = limiter.attempt(for: UInt64.random(in: 0..<UInt64(Self.keys), using: &dice)) }
                    }
                }
            }
        }
        Self.report("limiter, 2 limits, \(Self.keys) keys, \(tasks) task(s)", share * tasks, in: elapsed)
    }
}
