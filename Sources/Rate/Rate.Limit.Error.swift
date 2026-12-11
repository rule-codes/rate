extension Rate.Limit {
    public enum Error: Swift.Error, Hashable, Sendable {
        case nonpositive
        case overflow
        case inverted
    }
}
