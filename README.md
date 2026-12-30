# rate

Use this package when something happens at a steady rate and you must say exactly when: video frames at 30000/1001 a second, audio samples at 48000 a second, a control loop at 120 a second.

Class: atom.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/rate", branch: "main")`
- `.product(name: "Rate", package: "rate")`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

## Products

- `Rate` (library)

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Rate

- `Rate` (struct)
- `Rate.Error` (enum)
