#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Rate
    import Testing

    extension Allocations {
        typealias Instant = ContinuousClock.Instant

        static let limit: Rate.Limit? = {
            do throws(Rate.Limit.Error) {
                return try Rate.Limit(5, per: .seconds(60), burst: 3)
            } catch {
                return nil
            }
        }()
        static let backoff: Rate.Limit.Backoff? = {
            do throws(Rate.Limit.Error) {
                return try Rate.Limit.Backoff(first: .seconds(1), ceiling: .seconds(8))
            } catch {
                return nil
            }
        }()
        static let start = ContinuousClock.now
        static let state: Rate.Limit.State<Instant> = {
            var state = Rate.Limit.State<Instant>(Self.limit.map { [$0] } ?? [], backoff: Self.backoff)
            _ = state.attempt(at: Self.start)
            return state
        }()
        static let table: Rate.Limit.Table<Int, Instant> = {
            var table = Rate.Limit.Table<Int, Instant>(Self.limit.map { [$0] } ?? [], backoff: Self.backoff)
            _ = table.attempt(for: 1, at: Self.start)
            return table
        }()

        @Test
        func `Rate Limit init by hand`() {
            Self.record("Rate.Limit.init(_:per:burst:)", expected: 0) {
                do throws(Rate.Limit.Error) {
                    Benchmark.consume(try Rate.Limit(5, per: .seconds(60), burst: 3))
                } catch {}
            }
        }

        @Test
        func `Rate Limit burst by hand`() {
            Self.record("Rate.Limit.burst", expected: 0) { Benchmark.consume(Self.limit?.burst) }
        }

        @Test
        func `Rate Limit rate by hand`() {
            Self.record("Rate.Limit.rate", expected: 15) { Benchmark.consume(Self.limit?.rate) }
        }

        @Test
        func `Rate Limit recovery by hand`() {
            Self.record("Rate.Limit.recovery", expected: 0) { Benchmark.consume(Self.limit?.recovery) }
        }

        @Test
        func `Rate Limit Backoff init by hand`() {
            Self.record("Rate.Limit.Backoff.init(first:ceiling:)", expected: 0) {
                do throws(Rate.Limit.Error) {
                    Benchmark.consume(try Rate.Limit.Backoff(first: .seconds(1), ceiling: .seconds(8)))
                } catch {}
            }
        }

        @Test
        func `Rate Limit Backoff delay by hand`() {
            Self.record("Rate.Limit.Backoff.delay(after:)", expected: 0) { Benchmark.consume(Self.backoff?.delay(after: 3)) }
        }

        @Test
        func `Rate Limit State init by hand`() {
            let limits = Self.limit.map { [$0] } ?? []
            Self.record("Rate.Limit.State.init(_:backoff:)", expected: 0) {
                Benchmark.consume(Rate.Limit.State<Instant>(limits, backoff: Self.backoff))
            }
        }

        @Test
        func `Rate Limit State attempt by hand`() {
            var state = Self.state
            Self.record("Rate.Limit.State.attempt(_:at:)", expected: 0) {
                Benchmark.consume(state.attempt(at: Self.start + .seconds(1)))
            }
        }

        @Test
        func `Rate Limit Decision admitted by hand`() {
            var state = Self.state
            let decision = state.attempt(at: Self.start + .seconds(1))
            Self.record("Rate.Limit.Decision.admitted", expected: 0) { Benchmark.consume(decision.admitted) }
        }

        @Test
        func `Rate Limit State hold by hand`() {
            var state = Self.state
            Self.record("Rate.Limit.State.hold(until:at:)", expected: 0) {
                state.hold(until: Self.start + .seconds(30), at: Self.start + .seconds(1))
                Benchmark.consume(state)
            }
        }

        @Test
        func `Rate Limit State penalise by hand`() {
            var state = Self.state
            Self.record("Rate.Limit.State.penalise(at:)", expected: 0) {
                Benchmark.consume(state.penalise(at: Self.start + .seconds(1)))
            }
        }

        @Test
        func `Rate Limit State forgive by hand`() {
            var state = Self.state
            Self.record("Rate.Limit.State.forgive()", expected: 0) {
                state.forgive()
                Benchmark.consume(state)
            }
        }

        @Test
        func `Rate Limit Table init by hand`() {
            let limits = Self.limit.map { [$0] } ?? []
            Self.record("Rate.Limit.Table.init(_:backoff:)", expected: 0) {
                Benchmark.consume(Rate.Limit.Table<Int, Instant>(limits, backoff: Self.backoff))
            }
        }

        @Test
        func `Rate Limit Table attempt by hand`() {
            var table = Self.table
            Self.record("Rate.Limit.Table.attempt(_:for:at:)", expected: 0) {
                Benchmark.consume(table.attempt(for: 1, at: Self.start + .seconds(1)))
            }
        }

        @Test
        func `Rate Limit Table count by hand`() {
            Self.record("Rate.Limit.Table.count", expected: 0) { Benchmark.consume(Self.table.count) }
        }

        @Test
        func `Rate Limit Table forgive by hand`() {
            var table = Self.table
            Self.record("Rate.Limit.Table.forgive(_:)", expected: 0) {
                table.forgive(1)
                Benchmark.consume(table)
            }
        }

        @Test
        func `Rate Limit Table hold by hand`() {
            var table = Self.table
            Self.record("Rate.Limit.Table.hold(_:until:at:)", expected: 0) {
                table.hold(1, until: Self.start + .seconds(30), at: Self.start + .seconds(1))
                Benchmark.consume(table)
            }
        }

        @Test
        func `Rate Limit Table penalise by hand`() {
            var table = Self.table
            Self.record("Rate.Limit.Table.penalise(_:at:)", expected: 0) {
                Benchmark.consume(table.penalise(1, at: Self.start + .seconds(1)))
            }
        }
    }
#endif
