#if !hasFeature(Embedded)
    public import Cardinal
    public import Clock_Concurrency
    public import Lock

    extension Rate {
        /// A table of limits that tasks share: one lock around the table, and a clock that says when.
        ///
        /// A decision reads the clock and changes the table inside the lock and never suspends, so of attempts
        /// that arrive together no two take the same unit. The same limiter serves a server that refuses and a
        /// caller that waits its turn under someone else's limit.
        public final class Limiter<Key: Hashable & Sendable, Timer: Clock.Nonsending>: Sendable where Timer.Duration == Duration {
            /// The clock decisions are made at and waits sleep on.
            public let clock: Timer

            @usableFromInline
            let table: Lock<Rate.Limit.Table<Key, Timer.Instant>>

            @inlinable
            public init(_ limits: [Rate.Limit], backoff: Rate.Limit.Backoff? = nil, clock: Timer) {
                self.clock = clock
                self.table = Lock(Rate.Limit.Table(limits, backoff: backoff))
            }
        }
    }

    extension Rate.Limiter {
        /// Decides now whether `cost` units may happen for `key`, and consumes them from every limit if so.
        @inlinable
        public func attempt(_ cost: Cardinal = .one, for key: Key) -> Rate.Limit.Decision<Timer.Instant> {
            table.withLock { table in table.attempt(cost, for: key, at: clock.now) }
        }

        /// Waits until `cost` units may happen for `key`, and consumes them. It sleeps until each refusal's
        /// retry instant and tries again, so waiters are admitted in the order they wake, not the order they
        /// came. Fails with `.cancelled` when the task is cancelled, before consuming anything, and with
        /// `.impossible` when no instant admits the cost.
        @inlinable
        @discardableResult
        public func admission(_ cost: Cardinal = .one, for key: Key) async throws(Error) -> Rate.Limit.Decision<Timer.Instant> {
            while true {
                guard !Task.isCancelled else { throw .cancelled }
                let decision = attempt(cost, for: key)
                switch decision.verdict {
                case .admitted:
                    return decision
                case .impossible:
                    throw .impossible
                case .refused(let retry):
                    do {
                        try await clock.sleep(until: retry, tolerance: nil)
                    } catch {
                        throw .cancelled
                    }
                }
            }
        }

        /// Refuses every attempt for `key` for `duration` from now, as a server's `Retry-After` asks.
        @inlinable
        public func hold(_ key: Key, for duration: Duration) {
            table.withLock { table in
                let now = clock.now
                table.hold(key, until: now.advanced(by: duration), at: now)
            }
        }

        /// Counts one more failure for `key` now and holds the key for the backoff's delay after that many. It
        /// gives the instant the key is held until. Traps for a limiter with no backoff.
        @inlinable
        @discardableResult
        public func penalise(_ key: Key) -> Timer.Instant {
            table.withLock { table in table.penalise(key, at: clock.now) }
        }

        /// Forgets the strikes of `key`, as after a success.
        @inlinable
        public func forgive(_ key: Key) {
            table.withLock { table in table.forgive(key) }
        }

        /// How many keys the limiter holds.
        @inlinable
        public var count: Int {
            table.withLock { table in table.count }
        }
    }
#endif
