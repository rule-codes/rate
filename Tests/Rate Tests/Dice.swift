import Rate

/// SplitMix64: the same numbers for the same seed, on every platform.
struct Dice: RandomNumberGenerator {
    var state: UInt64

    init(seed: UInt64) { self.state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234_5678_9ABC_DEF1 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

extension Dice {
    /// Arrivals in order of time: instants that stand still, creep by attoseconds, land around the limit's own
    /// spacing or leap past its recovery, each with a cost from nothing to one above the burst.
    mutating func arrivals(_ count: Int, under limit: Rate.Limit) -> [(instant: Moment, cost: Int)] {
        let recovery = limit.recovery.attoseconds
        let burst = Int(clamping: limit.burst)
        let spacing = max(recovery / Int128(burst), 1)
        var now = Int128(Int.random(in: 0...1_000_000, using: &self))
        return (0..<count).map { _ in
            switch Int.random(in: 0..<10, using: &self) {
            case 0, 1: break
            case 2: now += Int128(Int.random(in: 1...3, using: &self))
            case 3: now += spacing
            case 4: now += max(0, spacing + Int128(Int.random(in: -2...2, using: &self)))
            case 5: now += recovery * 2
            case 6: now += max(0, recovery + Int128(Int.random(in: -2...2, using: &self)))
            default: now += Int128.random(in: 0...spacing * 2, using: &self)
            }
            let cost = Bool.random(using: &self) ? 1 : Int.random(in: 0...burst + 1, using: &self)
            return (Moment(now), cost)
        }
    }
}
