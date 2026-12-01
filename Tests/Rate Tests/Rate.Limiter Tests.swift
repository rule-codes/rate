import Clock_Concurrency
import Rate
import Testing

extension `Rate Tests` {
    @Suite
    struct `A limiter shares a table between tasks, and waits` {}
}

extension `Rate Tests`.`A limiter shares a table between tasks, and waits` {
    @MainActor
    final class Flag {
        var raised = false
    }

    @Test
    func `of attempts that arrive together, only the burst is admitted`() async throws {
        let limiter = Rate.Limiter<Int, ContinuousClock>([try Rate.Limit(1, per: .seconds(3600), burst: 100)], clock: ContinuousClock())
        let admitted = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<64 {
                group.addTask {
                    (0..<50).count { _ in limiter.attempt(for: 7).admitted }
                }
            }
            return await group.reduce(0, +)
        }
        #expect(admitted == 100)
        #expect(limiter.count == 1)
    }

    @MainActor
    @Test
    func `a caller that waits is admitted at the retry instant, and not before`() async throws {
        let clock = Clock.Test()
        let limiter = Rate.Limiter<String, Clock.Test>([try Rate.Limit(1, per: .seconds(1))], clock: clock)
        let flag = Flag()
        try await limiter.admission(for: "host")
        let task = Task.immediate { @MainActor in
            let decision = try await limiter.admission(for: "host")
            flag.raised = true
            return decision
        }
        await clock.advance(by: .milliseconds(999))
        #expect(!flag.raised)
        await clock.advance(by: .milliseconds(1))
        #expect(flag.raised)
        #expect(try await task.value.admitted)
        #expect(!limiter.attempt(for: "host").admitted)
    }

    @MainActor
    @Test
    func `a waiter that is cancelled fails and consumes nothing`() async throws {
        let clock = Clock.Test()
        let limiter = Rate.Limiter<String, Clock.Test>([try Rate.Limit(1, per: .seconds(1))], clock: clock)
        try await limiter.admission(for: "host")
        let task = Task.immediate { @MainActor in try await limiter.admission(for: "host") }
        task.cancel()
        await #expect(throws: Rate.Limiter<String, Clock.Test>.Error.cancelled) { try await task.value }
        await clock.advance(by: .seconds(1))
        #expect(limiter.attempt(for: "host").admitted)
        let cancelled = Task { @MainActor in try await limiter.admission(0, for: "other") }
        cancelled.cancel()
        await #expect(throws: Rate.Limiter<String, Clock.Test>.Error.cancelled) { try await cancelled.value }
    }

    @MainActor
    @Test
    func `a cost above the burst is impossible, and a waiter does not wait for it`() async throws {
        let limiter = Rate.Limiter<String, Clock.Test>([try Rate.Limit(2, per: .seconds(1))], clock: Clock.Test())
        await #expect(throws: Rate.Limiter<String, Clock.Test>.Error.impossible) { try await limiter.admission(3, for: "host") }
        #expect(limiter.attempt(2, for: "host").admitted)
    }

    @MainActor
    @Test
    func `a caller follows a server's Retry-After: held for that long, then admitted`() async throws {
        let clock = Clock.Test()
        let limiter = Rate.Limiter<String, Clock.Test>([try Rate.Limit(10, per: .seconds(1))], clock: clock)
        limiter.hold("host", for: .seconds(30))
        #expect(limiter.attempt(for: "host").verdict == .refused(retry: clock.now.advanced(by: .seconds(30))))
        #expect(limiter.attempt(for: "elsewhere").admitted)
        let flag = Flag()
        let task = Task.immediate { @MainActor in
            try await limiter.admission(for: "host")
            flag.raised = true
        }
        await clock.advance(by: .seconds(29))
        #expect(!flag.raised)
        await clock.advance(by: .seconds(1))
        #expect(flag.raised)
        try await task.value
    }

    @MainActor
    @Test
    func `strikes hold a key through the limiter, and a success forgives them`() async throws {
        let clock = Clock.Test()
        let backoff = try Rate.Limit.Backoff(first: .seconds(1), ceiling: .seconds(60))
        let limiter = Rate.Limiter<String, Clock.Test>([try Rate.Limit(10, per: .seconds(1))], backoff: backoff, clock: clock)
        let start = clock.now
        #expect(limiter.penalise("user") == start.advanced(by: .seconds(1)))
        #expect(limiter.attempt(for: "user").verdict == .refused(retry: start.advanced(by: .seconds(1))))
        await clock.advance(by: .seconds(1))
        #expect(limiter.penalise("user") == start.advanced(by: .seconds(3)))
        await clock.advance(by: .seconds(2))
        #expect(limiter.attempt(for: "user").admitted)
        limiter.forgive("user")
        #expect(limiter.penalise("user") == start.advanced(by: .seconds(4)))
    }
}
