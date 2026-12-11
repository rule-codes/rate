extension Rate.Limit {
    public enum Verdict<Instant: InstantProtocol>: Hashable, Sendable {
        case admitted
        case refused(retry: Instant)
        case impossible
    }
}
