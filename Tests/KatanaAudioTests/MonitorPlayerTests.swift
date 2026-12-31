#if os(macOS)
import CoreAudio
import os
import Testing
@testable import KatanaAudio

struct MonitorPlayerTests {

    private static let frames = 64

    /// Runs the audio block like the system does, each stream is stereo and filled with a single value.
    private func play(
        _ inputs: [Float], outputs: Int, gain: Float, skipping: Int = 0, writing: Int = 1, times: Int = 2
    ) -> [[Float]] {

        let sound = MonitorPlayer.sound(
            gain: OSAllocatedUnfairLock(initialState: gain), skippingInputs: skipping, outputs: writing
        )
        let input = buffers(inputs), output = buffers([Float](repeating: 9, count: outputs))
        defer { free(input); free(output) }

        var now = AudioTimeStamp()
        for _ in 0..<times { sound(&now, input.unsafePointer, &now, output.unsafeMutablePointer, &now) }

        return output.map { buffer in
            Array(UnsafeBufferPointer(start: buffer.mData!.assumingMemoryBound(to: Float.self), count: Self.frames * 2))
        }
    }

    private func buffers(_ values: [Float]) -> UnsafeMutableAudioBufferListPointer {
        let ret = AudioBufferList.allocate(maximumBuffers: values.count)
        for (index, value) in values.enumerated() {
            let data = UnsafeMutablePointer<Float>.allocate(capacity: Self.frames * 2)
            data.initialize(repeating: value, count: Self.frames * 2)
            ret[index] = AudioBuffer(mNumberChannels: 2, mDataByteSize: UInt32(Self.frames * 8), mData: data)
        }
        return ret
    }

    private func free(_ list: UnsafeMutableAudioBufferListPointer) {
        for buffer in list { buffer.mData?.deallocate() }
        list.unsafeMutablePointer.deallocate()
    }

    /// The first time it goes up from silence, and from then on it plays at the volume we asked for.
    @Test func comesInWithoutAClick() {

        let first = play([0.5], outputs: 1, gain: 0.5, times: 1)[0]
        #expect(first[0] < 0.01)
        #expect(first.last == 0.25)
        #expect(play([0.5], outputs: 1, gain: 0.5)[0].allSatisfy { $0 == 0.25 })
    }

    /// The streams of the speakers come first and the ones of the amp last, on both sides.
    @Test func theAmpNeverHearsItself() {

        let output = play([0.5], outputs: 2, gain: 1)
        #expect(output[0].allSatisfy { $0 == 0.5 })
        #expect(output[1].allSatisfy { $0 == 0 })
    }

    @Test func skipsTheMicrophoneOfTheHeadphones() {
        #expect(play([0.9, 0.5], outputs: 1, gain: 1, skipping: 1)[0].allSatisfy { $0 == 0.5 })
    }

    @Test func isSilentWithoutTheAmp() {
        #expect(play([0.9], outputs: 1, gain: 1, skipping: 1)[0].allSatisfy { $0 == 0 })
    }

    /// The boost can take a loud note way over the maximum, and it has to stay under it from the very first sample.
    @Test func aLoudNoteIsTurnedDownAndNotCut() {
        let output = play([0.5], outputs: 1, gain: 16, times: 3)[0]
        #expect(output.allSatisfy { $0 <= 0.951 && $0 > 0.9 })
    }

    /// We boost a low E a lot, let the limiter settle, and what comes out has to be the same wave but smaller.
    @Test func aLowNoteKeepsItsShape() {

        let sound = MonitorPlayer.sound(gain: OSAllocatedUnfairLock(initialState: 16), skippingInputs: 0, outputs: 1)
        let input = buffers([0]), output = buffers([0])
        defer { free(input); free(output) }

        let sent = input[0].mData!.assumingMemoryBound(to: Float.self)
        let heard = output[0].mData!.assumingMemoryBound(to: Float.self)
        var now = AudioTimeStamp(), pairs: [(sent: Float, heard: Float)] = []

        for block in 0..<750 { //a second
            for frame in 0..<Self.frames {
                let value = 0.3 * sin(2 * Float.pi * 40 * Float((block * Self.frames + frame) % 48_000) / 48_000)
                sent[frame * 2] = value
                sent[frame * 2 + 1] = value
            }
            sound(&now, input.unsafePointer, &now, output.unsafeMutablePointer, &now)
            if block > 375 { pairs += (0..<Self.frames).map { (sent[$0 * 2], heard[$0 * 2]) } }
        }

        let loudest = pairs.map(\.heard).max()!
        #expect(loudest > 0.9 && loudest <= 0.951)
        #expect(pairs.allSatisfy { abs($0.heard - $0.sent * loudest / 0.3) < 0.005 })
    }

    @Test func playsLikeTheAmpSendsItAndUpToSixteenTimesLouder() {
        let monitor = AmpMonitor()
        #expect(abs(monitor.target.withLock { $0 } - 1) < 0.001)
        monitor.volume = 1
        #expect(abs(monitor.target.withLock { $0 } - 15.625) < 0.001)
    }

    @Test func theVolumeStaysInRange() {
        let monitor = AmpMonitor(volume: 4)
        #expect(monitor.volume == 1)
        monitor.volume = -1
        #expect(monitor.volume == 0)
    }
}
#endif
