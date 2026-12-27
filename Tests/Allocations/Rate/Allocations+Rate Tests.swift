#if (os(macOS) || os(Linux)) && !DEBUG
    import Benchmark
    import Rate
    import Testing

    extension Allocations {
        static let rate: Rate = {
            do throws(Rate.Error) {
                return try Rate(24000, per: 1001)
            } catch {
                preconditionFailure("a positive count over positive units is a rate")
            }
        }()
        static let instant: Rational? = {
            do throws(Rational.Error) {
                return try Rational(numerator: 7 as Integer, denominator: 3 as Integer)
            } catch {
                return nil
            }
        }()

        @Test
        func `Rate init frequency by hand`() {
            let frequency = Rational(24 as Integer)
            Self.record("Rate.init(_:)", expected: 0) {
                do throws(Rate.Error) { Benchmark.consume(try Rate(frequency)) } catch {}
            }
        }

        @Test
        func `Rate init count per by hand`() {
            Self.record("Rate.init(_:per:)", expected: 19) {
                do throws(Rate.Error) { Benchmark.consume(try Rate(24000, per: 1001)) } catch {}
            }
        }

        @Test
        func `Rate period by hand`() {
            Self.record("Rate.period", expected: 0) { Benchmark.consume(Self.rate.period) }
        }

        @Test
        func `Rate start by hand`() {
            Self.record("Rate.start(of:)", expected: 16) { Benchmark.consume(Self.rate.start(of: 48)) }
        }

        @Test
        func `Rate centre by hand`() {
            Self.record("Rate.centre(of:)", expected: 86) { Benchmark.consume(Self.rate.centre(of: 48)) }
        }

        @Test
        func `Rate elapsed by hand`() {
            Self.record("Rate.elapsed(at:)", expected: 31) { Benchmark.consume(Self.rate.elapsed(at: 48)) }
        }

        @Test
        func `Rate instant over by hand`() {
            Self.record("Rate.instant(_:over:)", expected: 34) {
                do throws(Rational.Error) { Benchmark.consume(try Self.rate.instant(3, over: 2)) } catch {}
            }
        }

        @Test
        func `Rate instant by hand`() {
            Self.record("Rate.instant(_:)", expected: 0) { Benchmark.consume(Self.rate.instant(48)) }
        }

        @Test
        func `Rate instant at by hand`() {
            let position = Rational(48 as Integer)
            Self.record("Rate.instant(at:)", expected: 13) { Benchmark.consume(Self.rate.instant(at: position)) }
        }

        @Test
        func `Rate position by hand`() {
            Self.record("Rate.position(at:)", expected: 19) { Benchmark.consume(Self.instant.map(Self.rate.position(at:))) }
        }

        @Test
        func `Rate index by hand`() {
            Self.record("Rate.index(at:)", expected: 21) { Benchmark.consume(Self.instant.map(Self.rate.index(at:))) }
        }

        @Test
        func `Rate started before by hand`() {
            Self.record("Rate.started(before:)", expected: 23) {
                Benchmark.consume(Self.instant.map(Self.rate.started(before:)))
            }
        }

        @Test
        func `Rate nearest rational by hand`() {
            Self.record("Rate.nearest(to:)", expected: 48) { Benchmark.consume(Self.instant.map { Self.rate.nearest(to: $0) }) }
        }

        @Test
        func `Rate nearest double by hand`() {
            Self.record("Rate.nearest(to:)", expected: 1) { Benchmark.consume(Self.rate.nearest(to: 2.5)) }
        }
    }
#endif
