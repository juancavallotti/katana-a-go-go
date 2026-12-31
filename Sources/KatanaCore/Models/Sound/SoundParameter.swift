/// One thing that can be changed in a sound: where it lives, what it accepts and how to show it.
public struct SoundParameter: Hashable, Sendable {

    public enum Style: Hashable, Sendable {
        case plain
        /// The middle is zero, "-10" or "+10".
        case centered(at: Int)
        case milliseconds
        case percent
        /// Reverb time, the amp counts tenths of a second starting at 0.1.
        case tenthsOfSecond
        /// The amp stores a position in the list of standard frequencies.
        case frequency
        /// The filters of the EQ, one end of the list is no filter at all.
        case lowCut
        case highCut
        /// How narrow the band is.
        case bandWidth
        /// The graphic EQ moves half a decibel at a time, and the middle is zero.
        case halfDecibels(center: Int)
        /// For lists we show from 1, like people count.
        case number
        /// The same, but the first one has a name of its own.
        case numberOr(String)
        /// The first one is off, and then it counts from 0.
        case offAndUp
        /// A piece of the list of frequencies, starting at this position.
        case frequencyFrom(Int)
        case halfMilliseconds
        /// One out of a few things that have a name.
        case choice([String])
    }

    public let block: SoundBlock
    public let offset: Int
    public let name: String
    public let range: ClosedRange<Int>
    public let style: Style

    /// Most values fit in one byte. The big ones, like the delay time, take four bytes with 4 bits each.
    public let isWide: Bool

    init(
        _ block: SoundBlock,
        _ offset: Int,
        _ name: String,
        _ range: ClosedRange<Int> = 0...100,
        style: Style = .plain,
        isWide: Bool = false
    ) {
        self.block = block
        self.offset = offset
        self.name = name
        self.range = range
        self.style = style
        self.isWide = isWide
    }

    /// The address on the sound that's playing. We never write anywhere else.
    public var address: AmpAddress { block.address().advanced(by: offset) }

    static let frequencies = [
        "20 Hz", "25 Hz", "31.5 Hz", "40 Hz", "50 Hz", "63 Hz", "80 Hz", "100 Hz", "125 Hz", "160 Hz",
        "200 Hz", "250 Hz", "315 Hz", "400 Hz", "500 Hz", "630 Hz", "800 Hz", "1 kHz", "1.25 kHz", "1.6 kHz",
        "2 kHz", "2.5 kHz", "3.15 kHz", "4 kHz", "5 kHz", "6.3 kHz", "8 kHz", "10 kHz",
    ]

    static let highCuts = [
        "630 Hz", "800 Hz", "1 kHz", "1.25 kHz", "1.6 kHz", "2 kHz", "2.5 kHz", "3.15 kHz", "4 kHz", "5 kHz",
        "6.3 kHz", "8 kHz", "10 kHz", "12.5 kHz", "Flat",
    ]

    static let bandWidths = ["0.5", "1", "2", "4", "8", "16"]

    var width: Int { isWide ? 4 : 1 }

    /// The names to choose from, nil when it's something that goes up and down.
    public var choices: [String]? {
        if case let .choice(names) = style { names } else { nil }
    }

    public func clamp(_ value: Int) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }

    public func encode(_ value: Int) -> [UInt8] {
        let value = clamp(value)
        return isWide ? [12, 8, 4, 0].map { UInt8((value >> $0) & 0x0F) } : [UInt8(value)]
    }

    func decode(_ bytes: ArraySlice<UInt8>) -> Int {
        isWide ? bytes.reduce(0) { ($0 << 4) | Int($1 & 0x0F) } : Int(bytes.first ?? 0)
    }

    public func text(for value: Int) -> String {
        switch style {
        case .plain:
            return "\(value)"
        case let .centered(center):
            return value > center ? "+\(value - center)" : "\(value - center)"
        case .milliseconds:
            return "\(value) ms"
        case .percent:
            return "\(value)%"
        case .tenthsOfSecond:
            return "\((value + 1) / 10).\((value + 1) % 10) s"
        case .frequency:
            return Self.frequencies[min(max(value, 0), Self.frequencies.count - 1)]
        case .lowCut:
            return value == 0 ? "Flat" : Self.frequencies[min(max(value - 1, 0), Self.frequencies.count - 1)]
        case .highCut:
            return Self.highCuts[min(max(value, 0), Self.highCuts.count - 1)]
        case .bandWidth:
            return Self.bandWidths[min(max(value, 0), Self.bandWidths.count - 1)]
        case let .halfDecibels(center):
            let halves = value - center
            let sign = halves > 0 ? "+" : halves < 0 ? "-" : ""
            return "\(sign)\(abs(halves) / 2)\(halves.isMultiple(of: 2) ? "" : ".5")"
        case .number:
            return "\(value + 1)"
        case let .numberOr(first):
            return value == 0 ? first : "\(value)"
        case .offAndUp:
            return value == 0 ? "Off" : "\(value - 1)"
        case let .frequencyFrom(start):
            return Self.frequencies[min(max(value + start, 0), Self.frequencies.count - 1)]
        case .halfMilliseconds:
            return "\(value / 2)\(value.isMultiple(of: 2) ? "" : ".5") ms"
        case let .choice(names):
            return names.indices.contains(value) ? names[value] : "\(value)"
        }
    }
}
