import Rate

struct Moment: InstantProtocol {
    var offset: Duration

    init(_ attoseconds: Int128) { self.offset = Duration(attoseconds: attoseconds) }

    func advanced(by duration: Duration) -> Moment { Moment((offset + duration).attoseconds) }

    func duration(to other: Moment) -> Duration { other.offset - offset }

    static func < (first: Moment, second: Moment) -> Bool { first.offset < second.offset }
}

extension Moment {
    var exact: Rational { Rational(Integer(offset.attoseconds)) }

    var before: Moment { Moment(offset.attoseconds - 1) }
}
