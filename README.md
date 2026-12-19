# rate

Use this package when something happens at a steady rate and you must say exactly when: video frames at 30000/1001 a second, audio samples at 48000 a second, a control loop at 120 a second. Start from `Rate`, an exact positive fraction of ticks per unit of time, and ask it when a tick starts, which tick holds an instant, and how many ticks started before an instant. Instants are `Rational`s in whatever unit the rate is per; the rate does not know whether that is a second. When you need a conversion factor between two typed domains rather than a beat in time, use ratio. When you only need the fraction, use `Rational` from rational. When something must not happen faster than a rate, use `Throttle` from throttle.

## Laws

- A rate is positive. `Rate(_:)` fails with `.nonpositive` for zero or a negative fraction, and `Rate(_:per:)` fails with `.units` when the ticks are counted over no units. Equal fractions are equal rates: 60 per 2 is 30 per 1.
- `frequency` is the rate as a fraction, ticks per unit of time, and `period` is one over it, exactly.
- Tick zero starts at instant zero. Tick `index` starts at `index` periods and lasts up to, but not at, the start of the next, so every instant belongs to exactly one tick. Indices run below zero for instants before zero.
- `centre(of:)` is as far from the tick's start as from the next tick's start.
- `instant(at:)` takes a position in ticks, any fraction, to its instant, and `position(at:)` takes it back: `position(at: instant(at: p))` is `p`. At a whole number `instant(at:)` is `start(of:)`, and the floor of `position(at:)` is `index(at:)`.
- `index(at:)` is the tick that holds the instant: `index(at: start(of: i))` is `i`, and so is the index at any instant up to, but not at, `start(of: i + 1)`.
- `started(before:)` counts the ticks that start before the instant, from tick zero. At a tick's start it equals `index(at:)`; anywhere inside a tick it is one more.
- `nearest(to:)` is the tick whose start is nearest an instant: exact for a `Rational`, the later of two as near, and in floating point for a `Double`, the one farther from tick zero.
- Nothing else rounds and nothing else overflows: indices are arbitrary-precision `Integer`s and instants are `Rational`s. So differences of `started(before:)` or of `index(at:)` over consecutive stretches add up to the value for the whole stretch. The audio samples that start in each video frame, summed over any run of frames, are exactly the samples that start in the run: at 48000 a second against 30000/1001 a second the counts are 1602 and 1601 and never drift.
