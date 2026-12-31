import Foundation

/// The note closest to a frequency and how far from it we are.
public struct Note: Equatable, Sendable {

    public static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    public let name: String
    public let octave: Int
    /// From -50 to 50, negative is flat.
    public let cents: Double

    /// So close that nobody can hear the difference.
    public let isInTune: Bool

    /// The reference is the A above the middle C, 440 for almost everybody.
    public init?(frequency: Double, reference: Double = 440) {

        guard frequency > 0, reference > 0 else { return nil }

        //counting half steps from that A, which is number 69 in midi.
        let position = 69 + 12 * log2(frequency / reference)
        let nearest = position.rounded()
        guard (0...127).contains(nearest) else { return nil }

        let cents = (position - nearest) * 100
        self.init(number: Int(nearest), cents: cents, isInTune: abs(cents) < 3)
    }

    /// The way the amp says it: the midi number of the note, and then where we are between -50 and 50 cents, in
    /// hundredths and counting from 0. That number comes in four bytes with 4 bits each. The last byte says if it's in
    /// tune, the amp is happy with 4 cents. When it's quiet the note is 0.
    public init?(ampReading bytes: [UInt8]) {

        guard bytes.count == 6, bytes[0] > 0 else { return nil }

        let position = bytes[1...4].reduce(0) { $0 << 4 | Int($1 & 0x0F) }
        self.init(number: Int(bytes[0]), cents: Double(position - 5000) / 100, isInTune: bytes[5] == 1)
    }

    private init(number: Int, cents: Double, isInTune: Bool) {
        name = Self.names[number % 12]
        octave = number / 12 - 1
        self.cents = cents
        self.isInTune = isInTune
    }
}
