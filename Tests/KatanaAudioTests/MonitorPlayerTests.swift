#if os(macOS)
import CoreAudio
import os
import Testing
@testable import KatanaAudio

struct MonitorPlayerTests {

    private static let frames = 64

    /// Runs the audio block like the system does, each stream is stereo and filled with a single value.
    private func play(
        _ inputs: [Float], outputs: Int, gain: Float, skipping: Int = 0, writing: Int = 1, times: Int = 4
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

        //the limiter holds it for a moment, so it comes out in the second round.
        let first = play([0.5], outputs: 1, gain: 0.5, times: 2)[0]
        #expect(first[Limiter.delay * 2 - Self.frames * 2] < 0.01)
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

    @Test func playsLikeTheAmpSendsItAndUpToFourTimesLouder() {
        let monitor = AmpMonitor()
        #expect(abs(monitor.target.withLock { $0 } - 1) < 0.001)
        monitor.volume = 1
        #expect(abs(monitor.target.withLock { $0 } - 4) < 0.01)
    }

    @Test func theVolumeStaysInRange() {
        let monitor = AmpMonitor(volume: 4)
        #expect(monitor.volume == 1)
        monitor.volume = -1
        #expect(monitor.volume == 0)
    }
}
#endif
