import Accelerate
import Foundation

/// Listens to the sound of a string and tells its frequency.
///
/// It compares the sound with itself moved a bit in time: when it was moved by exactly one cycle both look the same.
/// This is the McLeod pitch method, it deals well with strings because it doesn't care if the harmonics are louder
/// than the note, and on a bass they usually are.
public struct PitchTracker: Sendable {

    //a 5 string bass goes down to 31 Hz, and the last fret of a guitar is around 1300.
    static let lowest = 27.0
    static let highest = 1400.0

    //below this it's only the noise of the pickups.
    static let quietest: Float = 0.002

    /// How sure we have to be, 1 is a perfect match.
    static let clarity: Float = 0.85

    private static let window = 4096
    private static let hop = 1536

    private let step: Int
    private let rate: Double
    private var leftover: [Float] = []
    private var recent: [Float] = []

    public init(sampleRate: Double) {
        //the notes are way below the rate of the audio, with fewer samples the same window covers more cycles.
        step = max(Int(sampleRate / 24_000), 1)
        rate = sampleRate / Double(step)
    }

    /// Takes the next piece of audio. Returns one reading for each hop, nil inside when there's no clear note.
    public mutating func hear(_ samples: [Float]) -> [Double?] {

        var ret: [Double?] = []
        leftover += samples

        let count = leftover.count / step
        for index in 0..<count {
            //the average is a cheap filter for what's above the new rate.
            recent.append(leftover[(index * step)..<((index + 1) * step)].reduce(0, +) / Float(step))

            //when the window is full we take a reading, and forget only what the next one doesn't need.
            if recent.count == Self.window {
                ret.append(Self.frequency(of: recent, rate: rate))
                recent.removeFirst(Self.hop)
            }
        }
        leftover.removeFirst(count * step)
        return ret
    }

    static func frequency(of samples: [Float], rate: Double) -> Double? {

        let average = samples.reduce(0, +) / Float(samples.count)
        let sound = samples.map { $0 - average }
        let energy = sound.reduce(0) { $0 + $1 * $1 }
        guard (energy / Float(sound.count)).squareRoot() > quietest else { return nil }

        let longest = min(Int(rate / lowest), sound.count / 2)
        let likeness = likeness(of: sound, upTo: longest + 1)

        //every bump is a candidate. The first ones are the note, the next ones are the same note an octave below and so
        //on, so we want the first that's almost as good as the best.
        var peaks: [Int] = []
        var isPastTheStart = false
        for lag in 1..<longest {
            if likeness[lag] < 0 { isPastTheStart = true }
            guard isPastTheStart, likeness[lag] > 0, likeness[lag] > likeness[lag - 1], likeness[lag] >= likeness[lag + 1] else { continue }
            peaks.append(lag)
        }
        guard let best = peaks.map({ top(of: likeness, near: $0).height }).max(), best > Double(clarity),
              let first = peaks.first(where: { top(of: likeness, near: $0).height > best * 0.93 })
        else { return nil }

        //high notes have very few samples per cycle. Measuring many cycles together and dividing is a lot more precise.
        var cycle = top(of: likeness, near: first).position
        var cycles = 2
        while cycle * Double(cycles) < Double(longest - 1) {
            let expected = Int((cycle * Double(cycles)).rounded())
            guard let lag = ((expected - 1)...(expected + 1)).max(by: { likeness[$0] < likeness[$1] }),
                  likeness[lag] > likeness[lag - 1], likeness[lag] >= likeness[lag + 1], likeness[lag] > clarity
            else { break }
            cycle = top(of: likeness, near: lag).position / Double(cycles)
            cycles += 1
        }

        let ret = rate / cycle
        return (lowest...highest).contains(ret) ? ret : nil
    }

    /// How much the sound looks like itself after moving it, for each possible move. Goes from -1 to 1.
    private static func likeness(of sound: [Float], upTo longest: Int) -> [Float] {
        //these are millions of multiplications for each reading, by hand it can't keep up with the audio.
        let squares = vDSP.multiply(sound, sound)
        var energy = 2 * vDSP.sum(squares)

        return (0...longest).map { lag in
            if lag > 0 { energy -= squares[lag - 1] + squares[sound.count - lag] }
            let match = vDSP.dot(sound[0..<(sound.count - lag)], sound[lag...])
            return energy > 0 ? 2 * match / energy : 0
        }
    }

    /// The real top is between samples, a parabola through the three around it gives us a good idea of where.
    private static func top(of values: [Float], near index: Int) -> (position: Double, height: Double) {

        let (left, center, right) = (Double(values[index - 1]), Double(values[index]), Double(values[index + 1]))
        let bend = left - 2 * center + right
        guard bend != 0 else { return (Double(index), center) }

        let shift = (left - right) / (2 * bend)
        return (Double(index) + shift, center - (left - right) * shift / 4)
    }
}
