import Foundation

/// The note closest to a frequency and how far from it we are.
public struct Note: Equatable, Sendable {

    public static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    public let name: String
    public let octave: Int
    /// From -50 to 50, negative is flat.
    public let cents: Double

    /// This close nobody can hear the difference.
    public var isInTune: Bool { abs(cents) < 3 }

    /// The reference is the A above the middle C, 440 for almost everybody.
    public init?(frequency: Double, reference: Double = 440) {

        guard frequency > 0, reference > 0 else { return nil }

        //counting half steps from that A, which is number 69 in midi.
        let position = 69 + 12 * log2(frequency / reference)
        let nearest = position.rounded()
        guard (0...127).contains(nearest) else { return nil }

        name = Self.names[Int(nearest) % 12]
        octave = Int(nearest) / 12 - 1
        cents = (position - nearest) * 100
    }
}
