#if os(iOS)
import AVFoundation
import KatanaCore

/// How a phone hears the amp for the tuner. Nothing is recorded here either.
final class PhoneTuner: @unchecked Sendable {

    private let engine = AVAudioEngine()

    //only the tap touches it.
    private var tracker: PitchTracker

    static func pitches() async throws -> AsyncStream<Double?> {

        //over Bluetooth there's no sound, and then there's no reason to bother anybody with the permission.
        guard try PhoneAudioSession.findTheAmp() != nil else { throw AmpAudioInput.Failure.notFound }
        guard await PhoneAudioSession.isAllowed else { throw AmpAudioInput.Failure.notAllowed }
        guard try PhoneAudioSession.enter() else { throw AmpAudioInput.Failure.notFound }

        let (ret, continuation) = AsyncStream<Double?>.makeStream(bufferingPolicy: .bufferingNewest(1))
        do {
            let tuner = try PhoneTuner(continuation)
            continuation.onTermination = { _ in tuner.stop() }
        } catch {
            PhoneAudioSession.leave()
            throw AmpAudioInput.Failure.couldNotStart
        }
        return ret
    }

    private init(_ continuation: AsyncStream<Double?>.Continuation) throws {

        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw AmpAudioInput.Failure.couldNotStart }
        tracker = PitchTracker(sampleRate: format.sampleRate)

        engine.inputNode.installTap(onBus: 0, bufferSize: 1536, format: format) { @Sendable [weak self] buffer, _ in
            self?.tracker.hear(Self.samples(of: buffer)).forEach { continuation.yield($0) }
        }
        try engine.start()
    }

    private func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        PhoneAudioSession.leave()
    }

    /// All the channels together as one.
    private static func samples(of buffer: AVAudioPCMBuffer) -> [Float] {
        guard let data = buffer.floatChannelData else { return [] }
        let channels = Int(buffer.format.channelCount)
        return (0..<Int(buffer.frameLength)).map { index in
            (0..<channels).reduce(Float(0)) { $0 + data[$1][index * buffer.stride] } / Float(channels)
        }
    }
}
#endif
