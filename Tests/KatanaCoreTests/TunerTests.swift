import Foundation
import Testing
@testable import KatanaCore

struct TunerTests {

    /// A string is a note with its harmonics, and on a bass the first harmonic is often louder than the note.
    func string(_ frequency: Double, rate: Double = 48_000, seconds: Double = 0.5, harmonics: [Double] = [0.5, 1, 0.6, 0.3, 0.2]) -> [Float] {
        (0..<Int(rate * seconds)).map { index in
            let time = Double(index) / rate
            let ret = harmonics.enumerated().reduce(0) { $0 + $1.element * sin(2 * .pi * frequency * Double($1.offset + 1) * time) }
            return Float(ret * 0.1 * exp(-time))
        }
    }

    func listen(to samples: [Float], rate: Double = 48_000) -> [Double?] {
        var tracker = PitchTracker(sampleRate: rate)
        //in pieces, like the audio really comes.
        return stride(from: 0, to: samples.count, by: 512).flatMap { tracker.hear(Array(samples[$0..<min($0 + 512, samples.count)])) }
    }

    @Test(arguments: [30.87, 41.2, 55, 73.42, 98, 82.41, 110, 146.83, 196, 246.94, 329.63, 659.26, 1174.66], [44_100.0, 48_000, 96_000])
    func hearsEveryStringWithinACent(_ frequency: Double, rate: Double) throws {

        let readings = listen(to: string(frequency, rate: rate), rate: rate)
        #expect(!readings.isEmpty)
        for reading in readings {
            let cents = 1200 * log2(try #require(reading) / frequency)
            #expect(abs(cents) < 1)
        }
    }

    @Test func aBitFlatIsNotInTune() throws {

        let flat = 55 * pow(2, -12.0 / 1200)
        let reading = try #require(listen(to: string(flat)).last ?? nil)
        let note = try #require(Note(frequency: reading))
        #expect(note.name == "A")
        #expect(note.octave == 1)
        #expect(abs(note.cents + 12) < 1)
        #expect(!note.isInTune)
    }

    @Test func noiseAndSilenceAreNotNotes() {

        var generator = SystemRandomNumberGenerator()
        let noise = (0..<24_000).map { _ in Float.random(in: -0.1...0.1, using: &generator) }
        #expect(listen(to: noise).allSatisfy { $0 == nil })
        #expect(listen(to: Array(repeating: 0, count: 24_000)).allSatisfy { $0 == nil })
    }

    /// These came out of the real amp with a bass plugged in.
    @Test func understandsTheTunerOfTheAmp() throws {

        let flatE = try #require(Note(ampReading: [0x1C, 0x00, 0x0D, 0x01, 0x0B, 0x00]))
        #expect(flatE.name == "E")
        #expect(flatE.octave == 1)
        #expect(flatE.cents == -16.45)
        #expect(!flatE.isInTune)

        let goodG = try #require(Note(ampReading: [0x2B, 0x01, 0x03, 0x0B, 0x04, 0x01]))
        #expect(goodG.name == "G")
        #expect(goodG.octave == 2)
        #expect(goodG.cents == 0.44)
        #expect(goodG.isInTune)

        //nobody is playing.
        #expect(Note(ampReading: [0x00, 0x01, 0x03, 0x08, 0x08, 0x01]) == nil)
        #expect(Note(ampReading: []) == nil)
    }

    @Test func theReferenceMovesTheNotes() throws {
        #expect(try #require(Note(frequency: 440)).cents == 0)
        #expect(try #require(Note(frequency: 442, reference: 442)).isInTune)
        #expect(try #require(Note(frequency: 440, reference: 445)).cents < -15)
        #expect(Note(frequency: 0) == nil)
    }
}
