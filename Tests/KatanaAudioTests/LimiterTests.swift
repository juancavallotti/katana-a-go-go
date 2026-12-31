import Foundation
import Testing
@testable import KatanaAudio

struct LimiterTests {

    private let rate = 48_000

    private func note(_ frequency: Float, loud: Float, seconds: Double = 1) -> [Float] {
        (0..<Int(seconds * Double(rate))).map { loud * sin(2 * .pi * frequency * Float($0 % rate) / Float(rate)) }
    }

    private func limited(_ sound: [Float]) -> [Float] {
        let limiter = Limiter()
        return sound.map { limiter.process($0, $0).left }
    }

    /// A quiet note, then a very loud one and then a click. Nothing can go over, not even the first sample.
    @Test func nothingGoesOverTheMaximum() {
        let sound = note(110, loud: 0.3, seconds: 0.2) + note(41, loud: 5, seconds: 0.2) + [9] + note(330, loud: 3, seconds: 0.2)
        #expect(limited(sound).allSatisfy { abs($0) <= Limiter.ceiling + 0.001 })
    }

    @Test func leavesTheQuietNotesAlone() {
        let sound = note(110, loud: 0.9)
        #expect(Array(limited(sound).dropFirst(Limiter.delay)) == Array(sound.dropLast(Limiter.delay)))
    }

    /// Once it settles, a low note has to come out as the same wave but smaller.
    @Test func aLowNoteKeepsItsShape() {

        let sound = note(40, loud: 4)
        let pairs = zip(sound.dropLast(Limiter.delay), limited(sound).dropFirst(Limiter.delay)).dropFirst(rate / 2)
        #expect(pairs.allSatisfy { abs($1 - $0 * Limiter.ceiling / 4) < 0.005 })
    }

    /// The old way was to turn it down at the very same sample, and that leaves the top of the wave flat.
    @Test func aLoudNoteDoesNotStartWithAFlatTop() {

        let start = limited(note(100, loud: 4, seconds: 0.01))
        let inARowAtTheTop = start.reduce(into: (now: 0, most: 0)) { count, value in
            count.now = value > Limiter.ceiling - 0.002 ? count.now + 1 : 0
            count.most = max(count.most, count.now)
        }.most
        #expect(inARowAtTheTop < 40) //all of the way up would be around 100.
    }

    @Test func cutsOnlyTheLows() {

        func level(_ frequency: Float) -> Float {
            var cut = LowCut(below: 90, rate: Double(rate))
            return note(frequency, loud: 1).map { cut.process($0) }.suffix(rate / 2).max()!
        }
        #expect(level(41) < 0.25)
        #expect(abs(level(90) - 0.707) < 0.01)
        #expect(level(300) > 0.98)
    }
}
