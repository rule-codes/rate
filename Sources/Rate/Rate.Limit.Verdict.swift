extension Rate.Limit {
    /// Whether an attempt may happen, and when it may if not now.
    public enum Verdict<Instant: InstantProtocol>: Hashable, Sendable {
        /// The attempt may happen, and its cost is consumed.
        case admitted
        /// The attempt may not happen now, and nothing is consumed. `retry` is the first instant that admits it
        /// if nothing else is consumed until then: the instant for RFC 9110's `Retry-After`.
        case refused(retry: Instant)
        /// No instant admits the attempt: its cost is above a burst. Nothing is consumed.
        case impossible
    }
}
