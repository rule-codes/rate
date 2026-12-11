extension Rate {
    public enum Error: Swift.Error, Hashable, Sendable {
        case nonpositive
        case units
    }
}
