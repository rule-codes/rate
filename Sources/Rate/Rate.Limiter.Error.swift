#if !hasFeature(Embedded)
    extension Rate.Limiter {
        public enum Error: Swift.Error, Hashable, Sendable {
            /// The task was cancelled while it waited. Nothing was consumed.
            case cancelled
            /// No instant admits the cost: it is above a burst.
            case impossible
        }
    }
#endif
